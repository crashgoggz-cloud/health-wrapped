import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Lightweight metadata descriptor for a single file inside a ZIP archive.
/// Safe to pass across Dart Isolates (pure primitives only).
class FastZipEntry {
  const FastZipEntry({
    required this.zipPath,
    required this.entryPath,
    required this.method,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
  });

  final String zipPath;
  final String entryPath;
  final int method; // 0 = STORE, 8 = DEFLATE
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
}

const int _eocdSig = 0x06054b50;
const int _zip64LocatorSig = 0x07064b50;
const int _zip64EocdSig = 0x06064b50;
const int _cdSig = 0x02014b50;
const int _lfhSig = 0x04034b50;

int _readUint64LE(ByteData view, int offset) {
  final lo = view.getUint32(offset, Endian.little);
  final hi = view.getUint32(offset + 4, Endian.little);
  return hi * 0x100000000 + lo;
}

int _readIntoBuffer(RandomAccessFile raf, int offset, Uint8List buf, int length) {
  raf.setPositionSync(offset);
  var readTotal = 0;
  while (readTotal < length) {
    final n = raf.readIntoSync(buf, readTotal, length);
    if (n <= 0) break;
    readTotal += n;
  }
  return readTotal;
}

Uint8List _readSlice(RandomAccessFile raf, int offset, int length) {
  final buf = Uint8List(length);
  final readTotal = _readIntoBuffer(raf, offset, buf, length);
  return readTotal == length ? buf : buf.sublist(0, readTotal);
}

String _decodeEntryName(Uint8List bytes) {
  var isAscii = true;
  var hasBackslash = false;
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    if (b >= 0x80) isAscii = false;
    if (b == 0x5C) hasBackslash = true;
  }
  final decoded = isAscii
      ? String.fromCharCodes(bytes)
      : utf8.decode(bytes, allowMalformed: true);
  return hasBackslash ? decoded.replaceAll('\\', '/') : decoded;
}

/// Scans ONLY the ZIP / ZIP64 Central Directory from disk via RandomAccessFile.
/// Uses near-zero RAM even on multi-GB Google Takeout archives.
List<FastZipEntry> listZipEntriesSync(String zipPath) {
  final raf = File(zipPath).openSync(mode: FileMode.read);
  try {
    final fileSize = raf.lengthSync();
    if (fileSize < 22) return const [];

    final tailLen = min(fileSize, 65557);
    final tailStart = fileSize - tailLen;
    final tail = _readSlice(raf, tailStart, tailLen);
    final tailView = ByteData.sublistView(tail);

    var eocdPos = -1;
    for (var i = tail.length - 22; i >= 0; i--) {
      if (tailView.getUint32(i, Endian.little) == _eocdSig) {
        final commentLen = tailView.getUint16(i + 20, Endian.little);
        if (i + 22 + commentLen == tail.length) {
          eocdPos = i;
          break;
        }
      }
    }
    if (eocdPos == -1) {
      throw const FormatException('Invalid ZIP archive: End of Central Directory not found.');
    }

    var cdEntries = tailView.getUint16(eocdPos + 10, Endian.little);
    var cdSize = tailView.getUint32(eocdPos + 12, Endian.little);
    var cdOffset = tailView.getUint32(eocdPos + 16, Endian.little);

    // Handle ZIP64 EOCD Locator if present
    final eocdAbsPos = tailStart + eocdPos;
    if (eocdAbsPos >= 20) {
      final locBuf = eocdPos >= 20
          ? Uint8List.sublistView(tail, eocdPos - 20, eocdPos)
          : _readSlice(raf, eocdAbsPos - 20, 20);
      final locView = ByteData.sublistView(locBuf);
      if (locView.getUint32(0, Endian.little) == _zip64LocatorSig) {
        final z64Offset = _readUint64LE(locView, 8);
        final z64Buf = _readSlice(raf, z64Offset, 56);
        final z64View = ByteData.sublistView(z64Buf);
        if (z64View.getUint32(0, Endian.little) == _zip64EocdSig) {
          cdEntries = _readUint64LE(z64View, 32);
          cdSize = _readUint64LE(z64View, 40);
          cdOffset = _readUint64LE(z64View, 48);
        }
      }
    }

    final cdBytes = _readSlice(raf, cdOffset, cdSize);
    final cdView = ByteData.sublistView(cdBytes);

    final entries = <FastZipEntry>[];
    var ptr = 0;

    for (var idx = 0; idx < cdEntries && ptr + 46 <= cdBytes.length; idx++) {
      if (cdView.getUint32(ptr, Endian.little) != _cdSig) break;

      final method = cdView.getUint16(ptr + 10, Endian.little);
      var compSize = cdView.getUint32(ptr + 20, Endian.little);
      var uncompSize = cdView.getUint32(ptr + 24, Endian.little);
      final nameLen = cdView.getUint16(ptr + 28, Endian.little);
      final extraLen = cdView.getUint16(ptr + 30, Endian.little);
      final commentLen = cdView.getUint16(ptr + 32, Endian.little);
      var localOffset = cdView.getUint32(ptr + 42, Endian.little);

      final nameBytes = Uint8List.sublistView(cdBytes, ptr + 46, ptr + 46 + nameLen);
      final entryPath = _decodeEntryName(nameBytes);

      if (uncompSize == 0xffffffff || compSize == 0xffffffff || localOffset == 0xffffffff) {
        var exPtr = ptr + 46 + nameLen;
        final exEnd = exPtr + extraLen;
        while (exPtr + 4 <= exEnd) {
          final headerId = cdView.getUint16(exPtr, Endian.little);
          final dataSize = cdView.getUint16(exPtr + 2, Endian.little);
          exPtr += 4;
          if (headerId == 0x0001) {
            var fPtr = exPtr;
            if (uncompSize == 0xffffffff && fPtr + 8 <= exPtr + dataSize) {
              uncompSize = _readUint64LE(cdView, fPtr);
              fPtr += 8;
            }
            if (compSize == 0xffffffff && fPtr + 8 <= exPtr + dataSize) {
              compSize = _readUint64LE(cdView, fPtr);
              fPtr += 8;
            }
            if (localOffset == 0xffffffff && fPtr + 8 <= exPtr + dataSize) {
              localOffset = _readUint64LE(cdView, fPtr);
              fPtr += 8;
            }
            break;
          }
          exPtr += dataSize;
        }
      }

      ptr += 46 + nameLen + extraLen + commentLen;

      if (entryPath.endsWith('/') || entryPath.contains('__MACOSX/')) continue;

      entries.add(FastZipEntry(
        zipPath: zipPath,
        entryPath: entryPath,
        method: method,
        compressedSize: compSize,
        uncompressedSize: uncompSize,
        localHeaderOffset: localOffset,
      ));
    }

    return entries;
  } finally {
    raf.closeSync();
  }
}

final ZLibDecoder _rawZlibDecoder = ZLibDecoder(raw: true);

/// Decompresses a single ZIP entry using Dart VM's native C zlib implementation
/// (~5x–10x faster than pure-Dart Inflate). Accepts an optional 30-byte scratch
/// buffer to avoid per-entry header allocations in tight worker loops.
List<int> readZipEntryBytesSync(
  RandomAccessFile raf,
  FastZipEntry entry, {
  Uint8List? lfhScratch,
}) {
  final lfh = lfhScratch ?? Uint8List(30);
  final got = _readIntoBuffer(raf, entry.localHeaderOffset, lfh, 30);
  if (got < 30) {
    throw FormatException('Truncated local file header for ${entry.entryPath}');
  }
  final lfhView = ByteData.sublistView(lfh);
  if (lfhView.getUint32(0, Endian.little) != _lfhSig) {
    throw FormatException('Invalid local file header for ${entry.entryPath}');
  }
  final nameLen = lfhView.getUint16(26, Endian.little);
  final extraLen = lfhView.getUint16(28, Endian.little);
  final dataStart = entry.localHeaderOffset + 30 + nameLen + extraLen;
  final raw = _readSlice(raf, dataStart, entry.compressedSize);

  if (entry.method == 0) {
    return raw;
  }
  if (entry.method == 8) {
    return _rawZlibDecoder.convert(raw);
  }
  throw UnsupportedError('Unsupported ZIP compression method ${entry.method}');
}
