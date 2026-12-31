import 'dart:ui';

const int _quote = 0x22; // "
const int _comma = 0x2C; // ,
const int _cr = 0x0D; // \r
const int _lf = 0x0A; // \n

/// RFC-4180 compliant CSV parser for small/medium files (summaries, exercises, sleep).
/// Uses `codeUnitAt` + substring slicing to avoid per-character String allocations.
List<Map<String, String>> parseCsv(String text) {
  if (text.isEmpty) return const [];
  final startOffset = text.codeUnitAt(0) == 0xFEFF ? 1 : 0;
  final len = text.length;

  final rows = <List<String>>[];
  var row = <String>[];
  StringBuffer? quotedBuf;
  var fieldStart = startOffset;
  var inQuotes = false;
  var hasNonEmpty = false;

  void finishField(int endIdx) {
    final String val;
    if (quotedBuf != null) {
      val = quotedBuf!.toString().trim();
      quotedBuf = null;
    } else {
      val = text.substring(fieldStart, endIdx).trim();
    }
    if (val.isNotEmpty) hasNonEmpty = true;
    row.add(val);
  }

  void finishRow() {
    if (hasNonEmpty) rows.add(row);
    row = <String>[];
    hasNonEmpty = false;
  }

  for (var i = startOffset; i < len; i++) {
    final c = text.codeUnitAt(i);
    if (inQuotes) {
      if (c == _quote) {
        if (i + 1 < len && text.codeUnitAt(i + 1) == _quote) {
          quotedBuf!.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        quotedBuf!.writeCharCode(c);
      }
    } else if (c == _quote) {
      inQuotes = true;
      quotedBuf ??= StringBuffer();
      if (i > fieldStart) {
        quotedBuf!.write(text.substring(fieldStart, i));
      }
    } else if (c == _comma) {
      finishField(i);
      fieldStart = i + 1;
    } else if (c == _cr) {
      finishField(i);
      finishRow();
      if (i + 1 < len && text.codeUnitAt(i + 1) == _lf) i++;
      fieldStart = i + 1;
    } else if (c == _lf) {
      finishField(i);
      finishRow();
      fieldStart = i + 1;
    }
  }

  if (quotedBuf != null || fieldStart < len || row.isNotEmpty) {
    finishField(len);
    finishRow();
  }

  if (rows.length < 2) return const [];
  final headers = rows.first;
  final hLen = headers.length;
  final result = List<Map<String, String>>.generate(rows.length - 1, (idx) {
    final values = rows[idx + 1];
    final map = <String, String>{};
    final vLen = values.length;
    for (var c = 0; c < hLen; c++) {
      map[headers[c]] = c < vLen ? values[c] : '';
    }
    return map;
  });
  return result;
}

/// Resolves case-insensitive CSV header names ONCE per file so row loops
/// perform O(1) map lookups instead of repeatedly calling `.toLowerCase()`.
class CsvColumnResolver {
  CsvColumnResolver(Iterable<String> headers) {
    for (final h in headers) {
      _entries.add((h, h.toLowerCase()));
    }
  }

  final List<(String original, String lower)> _entries = [];

  /// Resolves the first matching header key for [candidates] (exact then substring).
  List<String> resolveKeys(List<String> candidates) {
    final matched = <String>[];
    for (final cand in candidates) {
      for (final e in _entries) {
        if (e.$2 == cand && !matched.contains(e.$1)) {
          matched.add(e.$1);
        }
      }
    }
    for (final cand in candidates) {
      for (final e in _entries) {
        if (e.$2.contains(cand) && !matched.contains(e.$1)) {
          matched.add(e.$1);
        }
      }
    }
    return matched;
  }

  /// Picks the first non-empty value from [row] across pre-resolved [keys].
  static String pick(Map<String, String> row, List<String> keys) {
    for (var i = 0; i < keys.length; i++) {
      final v = row[keys[i]];
      if (v != null && v.isNotEmpty) return v;
    }
    return '';
  }
}

/// Splits a single CSV line quickly; uses fast `split(',')` when unquoted.
List<String> splitCsvLineFast(String line) {
  if (!line.contains('"')) {
    return line.split(',');
  }
  final cols = <String>[];
  final buf = StringBuffer();
  var inQuotes = false;
  final len = line.length;
  for (var i = 0; i < len; i++) {
    final c = line.codeUnitAt(i);
    if (inQuotes) {
      if (c == _quote) {
        if (i + 1 < len && line.codeUnitAt(i + 1) == _quote) {
          buf.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        buf.writeCharCode(c);
      }
    } else if (c == _quote) {
      inQuotes = true;
    } else if (c == _comma) {
      cols.add(buf.toString().trim());
      buf.clear();
    } else {
      buf.writeCharCode(c);
    }
  }
  cols.add(buf.toString().trim());
  return cols;
}

/// Finds the first matching header index using exact then substring case-insensitive match.
int findHeaderIndex(List<String> lowerHeaders, List<String> candidates) {
  for (final cand in candidates) {
    final idx = lowerHeaders.indexOf(cand);
    if (idx != -1) return idx;
  }
  for (final cand in candidates) {
    for (var i = 0; i < lowerHeaders.length; i++) {
      if (lowerHeaders[i].contains(cand)) return i;
    }
  }
  return -1;
}

/// Ultra-fast zero-Map, zero-LineSplitter CSV scanner for massive minute-by-minute metric files
/// (steps, distance, calories, AZM, resting HR). Walks newlines by offset and extracts only
/// the two target columns without allocating per-row Lists or Maps.
void scanFastTwoColumnCsv(
  String text, {
  required List<String> dateCandidates,
  required List<String> valueCandidates,
  required void Function(String dateStr, String valStr) onRow,
}) {
  final len = text.length;
  if (len == 0) return;

  var pos = text.codeUnitAt(0) == 0xFEFF ? 1 : 0;
  var nl = text.indexOf('\n', pos);
  var lineEnd = nl == -1 ? len : nl;
  if (lineEnd > pos && text.codeUnitAt(lineEnd - 1) == _cr) lineEnd--;
  if (lineEnd <= pos) return;

  final headerLine = text.substring(pos, lineEnd);
  final headerCols = splitCsvLineFast(headerLine).map((h) => h.trim().toLowerCase()).toList();
  final dateIdx = findHeaderIndex(headerCols, dateCandidates);
  final valIdx = findHeaderIndex(headerCols, valueCandidates);
  if (dateIdx == -1 || valIdx == -1) return;

  final maxIdx = dateIdx > valIdx ? dateIdx : valIdx;
  final isTwoCol = headerCols.length == 2 && maxIdx == 1;

  if (nl == -1) return;
  pos = nl + 1;

  // Monotonic next-quote pointer: O(N) across the ENTIRE file (never O(N^2)!)
  var nextQuote = text.indexOf('"', pos);
  var noMoreCommas = false;

  while (pos < len) {
    nl = text.indexOf('\n', pos);
    final nextPos = nl == -1 ? len : nl + 1;
    var end = nl == -1 ? len : nl;
    if (end > pos && text.codeUnitAt(end - 1) == _cr) end--;

    if (end > pos) {
      while (nextQuote != -1 && nextQuote < pos) {
        nextQuote = text.indexOf('"', pos);
      }
      final lineHasQuote = nextQuote != -1 && nextQuote < end;

      if (!lineHasQuote) {
        if (noMoreCommas) break;
        if (isTwoCol) {
          final comma = text.indexOf(',', pos);
          if (comma == -1) {
            noMoreCommas = true;
            break;
          }
          if (comma < end) {
            final c0 = text.substring(pos, comma);
            final c1 = text.substring(comma + 1, end);
            if (dateIdx == 0) {
              onRow(c0, c1);
            } else {
              onRow(c1, c0);
            }
          }
        } else {
          // Extract ONLY dateIdx and valIdx directly without List allocation
          String? dStr;
          String? vStr;
          var col = 0;
          var colStart = pos;
          while (col <= maxIdx && colStart <= end) {
            final cIdx = noMoreCommas ? -1 : text.indexOf(',', colStart);
            if (cIdx == -1) noMoreCommas = true;
            final hasCommaInLine = cIdx != -1 && cIdx < end;
            final colEnd = hasCommaInLine ? cIdx : end;
            if (col == dateIdx) {
              dStr = text.substring(colStart, colEnd);
            } else if (col == valIdx) {
              vStr = text.substring(colStart, colEnd);
            }
            if (!hasCommaInLine) break;
            colStart = cIdx + 1;
            col++;
          }
          if (dStr != null && vStr != null) {
            onRow(dStr, vStr);
          }
        }
      } else {
        final parts = splitCsvLineFast(text.substring(pos, end));
        if (parts.length > maxIdx) {
          onRow(parts[dateIdx], parts[valIdx]);
        }
      }
    }

    pos = nextPos;
  }
}

/// Zero-allocation check to skip zero/empty numeric strings before calling double.tryParse or toDateKey.
bool isZeroOrEmptyValue(String raw) {
  var start = 0;
  var end = raw.length;
  while (start < end && raw.codeUnitAt(start) <= 0x20) {
    start++;
  }
  while (end > start && raw.codeUnitAt(end - 1) <= 0x20) {
    end--;
  }
  final n = end - start;
  if (n == 0) return true;
  if (n == 1) return raw.codeUnitAt(start) == 0x30; // '0'
  // Check "0.0", "0.00", "0.000", etc. without allocating
  if (raw.codeUnitAt(start) != 0x30) return false;
  var sawDot = false;
  for (var i = start + 1; i < end; i++) {
    final c = raw.codeUnitAt(i);
    if (c == 0x2E) {
      if (sawDot) return false;
      sawDot = true;
    } else if (c != 0x30) {
      return false;
    }
  }
  return true;
}

double toDoubleSafe(dynamic value, [double fallback = 0]) {
  if (value == null) return fallback;
  if (value is num) return value.isFinite ? value.toDouble() : fallback;
  final s = value is String ? value : value.toString();
  final trimmed = (s.isNotEmpty && (s.codeUnitAt(0) <= 0x20 || s.codeUnitAt(s.length - 1) <= 0x20))
      ? s.trim()
      : s;
  if (trimmed.isEmpty) return fallback;
  final cleaned = trimmed.contains(',') ? trimmed.replaceAll(',', '') : trimmed;
  final parsed = double.tryParse(cleaned);
  return (parsed != null && parsed.isFinite) ? parsed : fallback;
}

int toIntSafe(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  return toDoubleSafe(value, fallback.toDouble()).round();
}

final RegExp _usDateRe = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2,4})');
final RegExp _usDateTimeRe = RegExp(
  r'^(\d{1,2})/(\d{1,2})/(\d{2,4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?',
);
final RegExp _nonAlnumRe = RegExp(r'[^a-z0-9]+');
final RegExp _trimUnderscoreRe = RegExp(r'^_|_$');

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

/// Extracts a YYYY-MM-DD key using zero-RegExp ASCII fast paths (~15x faster on large exports).
String? toDateKey(dynamic input) {
  if (input == null) return null;
  if (input is String) {
    final rawLen = input.length;
    if (rawLen < 6) return null;
    final s = (input.codeUnitAt(0) <= 0x20 || input.codeUnitAt(rawLen - 1) <= 0x20)
        ? input.trim()
        : input;
    final len = s.length;
    if (len < 6) return null;

    // Fast path 1: ISO YYYY-MM-DD... (e.g. "2026-06-10T08:01:00Z" or "2026-06-10")
    if (len >= 10 &&
        s.codeUnitAt(4) == 0x2D &&
        s.codeUnitAt(7) == 0x2D &&
        _isDigit(s.codeUnitAt(0)) &&
        _isDigit(s.codeUnitAt(1)) &&
        _isDigit(s.codeUnitAt(2)) &&
        _isDigit(s.codeUnitAt(3)) &&
        _isDigit(s.codeUnitAt(5)) &&
        _isDigit(s.codeUnitAt(6)) &&
        _isDigit(s.codeUnitAt(8)) &&
        _isDigit(s.codeUnitAt(9))) {
      return len == 10 ? s : s.substring(0, 10);
    }

    // Fast path 2: Fitbit US format "MM/DD/YY ..." (e.g. "05/10/26 08:00:00")
    if (len >= 8 &&
        s.codeUnitAt(2) == 0x2F &&
        s.codeUnitAt(5) == 0x2F &&
        _isDigit(s.codeUnitAt(0)) &&
        _isDigit(s.codeUnitAt(1)) &&
        _isDigit(s.codeUnitAt(3)) &&
        _isDigit(s.codeUnitAt(4)) &&
        _isDigit(s.codeUnitAt(6)) &&
        _isDigit(s.codeUnitAt(7))) {
      final mm = s.substring(0, 2);
      final dd = s.substring(3, 5);
      if (len >= 10 && _isDigit(s.codeUnitAt(8)) && _isDigit(s.codeUnitAt(9))) {
        return '${s.substring(6, 10)}-$mm-$dd';
      }
      final yy = (s.codeUnitAt(6) - 0x30) * 10 + (s.codeUnitAt(7) - 0x30);
      final yyyy = yy >= 70 ? '19${s.substring(6, 8)}' : '20${s.substring(6, 8)}';
      return '$yyyy-$mm-$dd';
    }

    // Fallback for M/D/YY or M/DD/YYYY
    final us = _usDateRe.firstMatch(s);
    if (us != null) {
      final m = us.group(1)!.padLeft(2, '0');
      final d = us.group(2)!.padLeft(2, '0');
      var y = us.group(3)!;
      if (y.length == 2) {
        final yn = int.tryParse(y) ?? 0;
        y = yn >= 70 ? '19$y' : '20$y';
      }
      return '$y-$m-$d';
    }
  }

  final dt = parseTimestamp(input);
  if (dt == null) return null;
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Parses ISO 8601 strings, Fitbit US timestamps, or epoch timestamps (s / ms / ns).
DateTime? parseTimestamp(dynamic input) {
  if (input == null) return null;
  if (input is DateTime) return input;
  if (input is num) {
    var ms = input.toInt();
    if (ms > 1000000000000000) {
      ms = ms ~/ 1000000; // ns -> ms
    } else if (ms < 100000000000) {
      ms = ms * 1000; // s -> ms
    }
    if (ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }
  final s = input.toString().trim();
  if (s.isEmpty) return null;

  final us = _usDateTimeRe.firstMatch(s);
  if (us != null) {
    var year = int.parse(us.group(3)!);
    if (year < 100) year += year >= 70 ? 1900 : 2000;
    return DateTime(
      year,
      int.parse(us.group(1)!),
      int.parse(us.group(2)!),
      int.tryParse(us.group(4) ?? '0') ?? 0,
      int.tryParse(us.group(5) ?? '0') ?? 0,
      int.tryParse(us.group(6) ?? '0') ?? 0,
    );
  }

  return DateTime.tryParse(s)?.toLocal();
}

const Map<String, String> _activityAliases = {
  'walking': 'Walking',
  'walk': 'Walking',
  'brisk_walking': 'Walking',
  'treadmill_walking': 'Walking',
  'running': 'Running',
  'run': 'Running',
  'jogging': 'Running',
  'treadmill_running': 'Running',
  'treadmill': 'Treadmill',
  'biking': 'Cycling',
  'cycling': 'Cycling',
  'bike': 'Cycling',
  'outdoor_bike': 'Cycling',
  'road_biking': 'Cycling',
  'mountain_biking': 'Mountain Biking',
  'spinning': 'Spinning',
  'stationary_biking': 'Indoor Cycling',
  'indoor_cycling': 'Indoor Cycling',
  'biking_stationary': 'Indoor Cycling',
  'swimming': 'Swimming',
  'swim': 'Swimming',
  'pool_swimming': 'Swimming',
  'open_water_swimming': 'Swimming',
  'hiking': 'Hiking',
  'hike': 'Hiking',
  'weights': 'Strength Training',
  'weightlifting': 'Strength Training',
  'weight_lifting': 'Strength Training',
  'strength_training': 'Strength Training',
  'gym': 'Strength Training',
  'circuit_training': 'Circuit Training',
  'hiit': 'HIIT',
  'high_intensity_interval_training': 'HIIT',
  'interval_workout': 'HIIT',
  'crossfit': 'CrossFit',
  'yoga': 'Yoga',
  'pilates': 'Pilates',
  'stretching': 'Stretching',
  'elliptical': 'Elliptical',
  'rowing': 'Rowing',
  'rowing_machine': 'Rowing',
  'ergometer': 'Rowing',
  'stair_climbing': 'Stair Climber',
  'stair_climbing_machine': 'Stair Climber',
  'stairclimber': 'Stair Climber',
  'tennis': 'Tennis',
  'badminton': 'Badminton',
  'squash': 'Squash',
  'pickleball': 'Pickleball',
  'basketball': 'Basketball',
  'soccer': 'Football / Soccer',
  'football_soccer': 'Football / Soccer',
  'golf': 'Golf',
  'boxing': 'Boxing',
  'kickboxing': 'Kickboxing',
  'martial_arts': 'Martial Arts',
  'dancing': 'Dancing',
  'aerobics': 'Aerobics',
  'workout': 'Workout',
  'sport': 'Sports',
  'calisthenics': 'Calisthenics',
  'core_training': 'Core Training',
  'skiing': 'Skiing',
  'snowboarding': 'Snowboarding',
  'kayaking': 'Kayaking',
  'paddling': 'Paddling',
  'rock_climbing': 'Rock Climbing',
  'climbing': 'Rock Climbing',
  'guided_breathing': 'Mindfulness',
  'meditation': 'Meditation',
  'other': 'Other Workout',
  'unknown': 'Other Workout',
};

const Set<String> _ignoredActivities = {
  'still',
  'in_vehicle',
  'tilting',
  'sleep',
  'sleeping',
  'sleep_light',
  'sleep_deep',
  'sleep_rem',
  'sleep_awake',
  'light_sleep',
  'deep_sleep',
  'rem_sleep',
  'awake',
  'sedentary',
};

String? normalizeActivityName(String? raw) {
  if (raw == null) return null;
  final cleaned = raw
      .trim()
      .toLowerCase()
      .replaceAll(_nonAlnumRe, '_')
      .replaceAll(_trimUnderscoreRe, '');

  if (cleaned.isEmpty || _ignoredActivities.contains(cleaned)) return null;
  final mapped = _activityAliases[cleaned];
  if (mapped != null) return mapped;

  return cleaned
      .split('_')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

class ActivityStyle {
  const ActivityStyle(this.emoji, this.color);
  final String emoji;
  final Color color;
}

ActivityStyle getActivityStyle(String name) {
  final n = name.toLowerCase();
  if (n.contains('run') || n.contains('treadmill')) {
    return const ActivityStyle('🏃', Color(0xFFFF4D6D));
  }
  if (n.contains('walk')) {
    return const ActivityStyle('🚶', Color(0xFF00F5D4));
  }
  if (n.contains('cycl') || n.contains('bik') || n.contains('spin')) {
    return const ActivityStyle('🚴', Color(0xFFFEE440));
  }
  if (n.contains('row')) {
    return const ActivityStyle('🚣', Color(0xFF00BBF9));
  }
  if (n.contains('swim')) {
    return const ActivityStyle('🏊', Color(0xFF38BDF8));
  }
  if (n.contains('hik')) {
    return const ActivityStyle('⛰️', Color(0xFF4ADE80));
  }
  if (n.contains('strength') ||
      n.contains('weight') ||
      n.contains('lift') ||
      n.contains('calisthenics')) {
    return const ActivityStyle('🏋️', Color(0xFFF97316));
  }
  if (n.contains('yoga') || n.contains('pilates') || n.contains('stretch')) {
    return const ActivityStyle('🧘', Color(0xFFC084FC));
  }
  if (n.contains('hiit') || n.contains('crossfit') || n.contains('circuit')) {
    return const ActivityStyle('⚡', Color(0xFFF43F5E));
  }
  if (n.contains('box') || n.contains('martial')) {
    return const ActivityStyle('🥊', Color(0xFFEF4444));
  }
  if (n.contains('tennis') ||
      n.contains('pickle') ||
      n.contains('squash') ||
      n.contains('badminton')) {
    return const ActivityStyle('🎾', Color(0xFFA3E635));
  }
  if (n.contains('soccer') || n.contains('football')) {
    return const ActivityStyle('⚽', Color(0xFF22C55E));
  }
  if (n.contains('basket')) {
    return const ActivityStyle('🏀', Color(0xFFFB923C));
  }
  if (n.contains('golf')) {
    return const ActivityStyle('⛳', Color(0xFF34D399));
  }
  if (n.contains('climb')) {
    return const ActivityStyle('🧗', Color(0xFFFBBF24));
  }
  if (n.contains('ski') || n.contains('snow')) {
    return const ActivityStyle('⛷️', Color(0xFF60A5FA));
  }
  if (n.contains('danc')) {
    return const ActivityStyle('💃', Color(0xFFEC4899));
  }
  if (n.contains('elliptical') || n.contains('stair')) {
    return const ActivityStyle('🔥', Color(0xFFFB7185));
  }
  return const ActivityStyle('💪', Color(0xFFA855F7));
}
