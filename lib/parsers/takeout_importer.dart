import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../models/health_dataset.dart';
import 'fast_zip_reader.dart';
import 'fitbit_parser.dart';
import 'google_fit_parser.dart';
import 'google_health_csv_parser.dart';
import 'health_connect_parser.dart';

// Hoisted filename RegExps (compiled once instead of per-entry during multi-thousand-file ZIP scans)
final RegExp _perDayCsvRe = RegExp(r'^\d{4}-\d{2}-\d{2}\.csv$');
final RegExp _fbStepsRe = RegExp(r'^(activities[-_])?steps[-_].*\.json$');
final RegExp _fbExerciseRe = RegExp(r'^exercise[-_].*\.json$');
final RegExp _fbSleepRe = RegExp(r'^sleep[-_].*\.json$');
final RegExp _fbDistRe = RegExp(r'^(activities[-_])?distance[-_].*\.json$');
final RegExp _fbCalRe = RegExp(r'^(activities[-_])?calories[-_].*\.json$');
final RegExp _fbRhrRe = RegExp(r'^resting[-_]heart[-_]rate[-_].*\.json$');
final RegExp _fbActiveRe = RegExp(r'^(moderately|very)[-_]active[-_]minutes[-_].*\.json$');
final RegExp _fbWeightRe = RegExp(r'^weight[-_].*\.json$');
final RegExp _fbVo2Re = RegExp(r'^(demographic[-_])?vo2[-_]?max[-_].*\.json$');
final RegExp _fbFloorsRe = RegExp(r'^(activities[-_])?(floors|elevation)[-_].*\.json$');
final RegExp _fbWaterRe = RegExp(r'^water([-_]logs)?[-_].*\.json$');

/// Safety caps for individual uncompressed entries to prevent mobile OOM on freak raw dumps.
/// Streaming CSV/TCX scanners handle up to 48 MB easily; DOM-parsed JSON is capped at 24 MB.
const int _maxTextEntryBytes = 48 * 1024 * 1024;
const int _maxJsonEntryBytes = 24 * 1024 * 1024;

bool _exceedsEntrySizeCap(HealthFileKind kind, int bytes) {
  if (kind == HealthFileKind.hcSqlite) return false;
  switch (kind) {
    case HealthFileKind.gfitAllDataJson:
    case HealthFileKind.gfitSessionJson:
    case HealthFileKind.fitbitStepsJson:
    case HealthFileKind.fitbitExerciseJson:
    case HealthFileKind.fitbitSleepJson:
    case HealthFileKind.fitbitDistanceJson:
    case HealthFileKind.fitbitCaloriesJson:
    case HealthFileKind.fitbitRhrJson:
    case HealthFileKind.fitbitActiveMinJson:
    case HealthFileKind.fitbitWeightJson:
    case HealthFileKind.fitbitVo2MaxJson:
    case HealthFileKind.fitbitFloorsJson:
    case HealthFileKind.fitbitWaterJson:
      return bytes > _maxJsonEntryBytes;
    default:
      return bytes > _maxTextEntryBytes;
  }
}

/// Cooperative cancellation handle that also kills any active worker Isolates immediately.
class ImportCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void onCancel(void Function() cb) {
    if (_cancelled) {
      cb();
    } else {
      _listeners.add(cb);
    }
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final cb in List<void Function()>.of(_listeners)) {
      try {
        cb();
      } catch (_) {}
    }
    _listeners.clear();
  }
}

class ImportCancelledException implements Exception {
  const ImportCancelledException();
  @override
  String toString() => 'Import cancelled.';
}

enum HealthFileKind {
  hcSqlite(1),
  gfitDailySummaryCsv(1),
  gfitPerDayCsv(3),
  gfitSessionJson(2),
  gfitTcx(2),
  gfitAllDataJson(4),
  fitbitStepsJson(2),
  fitbitExerciseJson(1),
  fitbitSleepJson(2),
  fitbitDistanceJson(2),
  fitbitCaloriesJson(2),
  fitbitRhrJson(2),
  fitbitActiveMinJson(2),
  fitbitWeightJson(2),
  fitbitVo2MaxJson(2),
  fitbitFloorsJson(2),
  fitbitWaterJson(2),
  fitbitAzmCsv(2),
  googleHealthCsv(2);

  const HealthFileKind(this.priority);
  final int priority;
}

bool _isHighVolumeIgnoredCsv(String base) {
  if (base.contains('heart_rate') &&
      !base.contains('resting') &&
      !base.contains('variability')) {
    return true;
  }
  return base.contains('temperature') ||
      base.contains('variation') ||
      base.contains('breathing') ||
      base.contains('respiratory') ||
      base.contains('location') ||
      base.contains('gps') ||
      base.contains('speed') ||
      base.contains('cadence') ||
      base.contains('altitude') ||
      base.contains('ecg') ||
      base.contains('eda') ||
      base.contains('ppg') ||
      base.contains('acceleromet') ||
      base.contains('gyro') ||
      base.contains('snore') ||
      base.contains('stress') ||
      base.contains('readiness') ||
      base.contains('glucose') ||
      base.contains('blood_pressure') ||
      base.contains('menstrual') ||
      base.contains('sleep_stages') ||
      base.contains('sleep_level');
}

/// Classifies a file path to decide whether & how to parse it.
/// Returns null for unrelated Takeout files (Photos, raw sensor dumps, etc.) so they
/// are skipped straight from the ZIP Central Directory without ever being decompressed.
HealthFileKind? classifyHealthFile(String path) {
  final lower = path.contains('\\') ? path.replaceAll('\\', '/').toLowerCase() : path.toLowerCase();
  if (lower.contains('__macosx/')) return null;

  final slashIdx = lower.lastIndexOf('/');
  final base = slashIdx == -1 ? lower : lower.substring(slashIdx + 1);
  if (base.isEmpty || base.codeUnitAt(0) == 0x2E) return null; // hidden dotfiles

  if (base.endsWith('.csv')) {
    if (base == 'daily activity metrics.csv' || base == 'daily summaries.csv') {
      return HealthFileKind.gfitDailySummaryCsv;
    }
    if (lower.contains('daily activity metrics')) {
      return _perDayCsvRe.hasMatch(base)
          ? HealthFileKind.gfitPerDayCsv
          : HealthFileKind.gfitDailySummaryCsv;
    }
    if (_isHighVolumeIgnoredCsv(base)) return null;
    if (base.contains('active_zone_minutes')) return HealthFileKind.fitbitAzmCsv;
    if (base.contains('step') ||
        base.contains('distance') ||
        base.contains('calor') ||
        base.contains('exercise') ||
        base.contains('workout') ||
        base.contains('sleep') ||
        base.contains('resting_heart_rate') ||
        base.contains('active_minutes') ||
        base.contains('move_minutes') ||
        base.contains('heart_points') ||
        base.contains('weight') ||
        base.contains('body_composition') ||
        base.contains('body_fat') ||
        base.contains('bmi') ||
        base.contains('spo2') ||
        base.contains('oxygen_saturation') ||
        base.contains('vo2') ||
        base.contains('cardio_fitness') ||
        base.contains('hrv') ||
        base.contains('heart_rate_variability') ||
        base.contains('floor') ||
        base.contains('hydration') ||
        base.contains('water')) {
      return HealthFileKind.googleHealthCsv;
    }
    return null;
  }

  if (base.endsWith('.json')) {
    if (lower.contains('all sessions/')) {
      return HealthFileKind.gfitSessionJson;
    }
    if ((base.startsWith('derived_com.google.') || base.startsWith('raw_com.google.')) &&
        (base.contains('step_count') ||
            base.contains('distance') ||
            base.contains('calories') ||
            base.contains('weight') ||
            base.contains('body.fat') ||
            base.contains('oxygen_saturation') ||
            base.contains('hydration'))) {
      return HealthFileKind.gfitAllDataJson;
    }
    if (_fbStepsRe.hasMatch(base)) return HealthFileKind.fitbitStepsJson;
    if (_fbExerciseRe.hasMatch(base)) return HealthFileKind.fitbitExerciseJson;
    if (_fbSleepRe.hasMatch(base)) return HealthFileKind.fitbitSleepJson;
    if (_fbDistRe.hasMatch(base)) return HealthFileKind.fitbitDistanceJson;
    if (_fbCalRe.hasMatch(base)) return HealthFileKind.fitbitCaloriesJson;
    if (_fbRhrRe.hasMatch(base)) return HealthFileKind.fitbitRhrJson;
    if (_fbActiveRe.hasMatch(base)) return HealthFileKind.fitbitActiveMinJson;
    if (_fbWeightRe.hasMatch(base)) return HealthFileKind.fitbitWeightJson;
    if (_fbVo2Re.hasMatch(base)) return HealthFileKind.fitbitVo2MaxJson;
    if (_fbFloorsRe.hasMatch(base)) return HealthFileKind.fitbitFloorsJson;
    if (_fbWaterRe.hasMatch(base)) return HealthFileKind.fitbitWaterJson;
    return null;
  }

  if (base.endsWith('.tcx')) return HealthFileKind.gfitTcx;
  if (base.endsWith('.db') || base.endsWith('.sqlite')) return HealthFileKind.hcSqlite;
  return null;
}

class _ZipWorkItem {
  const _ZipWorkItem(this.entry, this.kind);
  final FastZipEntry entry;
  final HealthFileKind kind;
}

class _LooseWorkItem {
  const _LooseWorkItem(this.path, this.kind);
  final String path;
  final HealthFileKind kind;
}

class _WorkerRequest {
  const _WorkerRequest({
    required this.sendPort,
    required this.workerId,
    required this.zipItems,
    required this.looseItems,
    required this.tempDirPath,
    required this.reportBatchSize,
  });

  final SendPort sendPort;
  final int workerId;
  final List<_ZipWorkItem> zipItems;
  final List<_LooseWorkItem> looseItems;
  final String tempDirPath;
  final int reportBatchSize;
}

class _WorkerResult {
  const _WorkerResult(this.workerId, this.dataset, this.extractedDbPaths);
  final int workerId;
  final HealthDataset dataset;
  final List<String> extractedDbPaths;
}

class IsolateParseResult {
  IsolateParseResult(
    this.dataset,
    this.extractedDbPaths,
    this.directDbPaths,
    this.sampleEntries,
  );
  final HealthDataset dataset;
  final List<String> extractedDbPaths;
  final List<String> directDbPaths;
  final List<String> sampleEntries;
}

String _baseName(String path) {
  final norm = path.contains('\\') ? path.replaceAll('\\', '/') : path;
  final idx = norm.lastIndexOf('/');
  return idx == -1 ? norm : norm.substring(idx + 1);
}

void _dispatchText(
  HealthFileKind kind,
  String text,
  String fullPath,
  String baseName,
  HealthDataset dataset,
) {
  switch (kind) {
    case HealthFileKind.gfitDailySummaryCsv:
      parseGoogleFitDailySummaryCsv(text, dataset);
    case HealthFileKind.gfitPerDayCsv:
      parseGoogleFitPerDayCsv(text, baseName, dataset);
    case HealthFileKind.gfitSessionJson:
      parseGoogleFitSessionJson(text, dataset);
    case HealthFileKind.gfitTcx:
      parseGoogleFitTcx(text, dataset);
    case HealthFileKind.gfitAllDataJson:
      parseGoogleFitAllDataJson(text, baseName, dataset);
    case HealthFileKind.fitbitStepsJson:
      parseFitbitStepsJson(text, dataset);
    case HealthFileKind.fitbitExerciseJson:
      parseFitbitExerciseJson(text, dataset);
    case HealthFileKind.fitbitSleepJson:
      parseFitbitSleepJson(text, dataset);
    case HealthFileKind.fitbitDistanceJson:
      parseFitbitDistanceJson(text, dataset);
    case HealthFileKind.fitbitCaloriesJson:
      parseFitbitCaloriesJson(text, dataset);
    case HealthFileKind.fitbitRhrJson:
      parseFitbitRestingHrJson(text, dataset);
    case HealthFileKind.fitbitActiveMinJson:
      parseFitbitActiveMinutesJson(text, baseName, dataset);
    case HealthFileKind.fitbitWeightJson:
      parseFitbitWeightJson(text, dataset);
    case HealthFileKind.fitbitVo2MaxJson:
      parseFitbitVo2MaxJson(text, dataset);
    case HealthFileKind.fitbitFloorsJson:
      parseFitbitFloorsJson(text, dataset);
    case HealthFileKind.fitbitWaterJson:
      parseFitbitWaterJson(text, dataset);
    case HealthFileKind.fitbitAzmCsv:
      parseFitbitAzmCsv(text, dataset);
    case HealthFileKind.googleHealthCsv:
      parseGoogleHealthMetricCsv(text, fullPath, dataset);
    case HealthFileKind.hcSqlite:
      break;
  }
}

/// Worker Isolate entrypoint: opens its own read-only RandomAccessFile handles,
/// decompresses entries with native C zlib, parses into a local HealthDataset,
/// and streams batch progress counts back to the UI Isolate.
void _workerEntry(_WorkerRequest req) {
  final dataset = HealthDataset();
  final extractedDbs = <String>[];
  final openFiles = <String, RandomAccessFile>{};
  final lfhScratch = Uint8List(30);
  var dbCounter = 0;
  var sinceLastReport = 0;
  final sw = Stopwatch()..start();

  void reportOne() {
    sinceLastReport++;
    if (sinceLastReport >= req.reportBatchSize || sw.elapsedMilliseconds >= 120) {
      req.sendPort.send(sinceLastReport);
      sinceLastReport = 0;
      sw.reset();
    }
  }

  try {
    for (final item in req.zipItems) {
      final entry = item.entry;
      final baseName = _baseName(entry.entryPath);
      try {
        if (_exceedsEntrySizeCap(item.kind, entry.uncompressedSize)) {
          // Skip freak multi-hundred-MB single text/JSON files so mobile RAM stays safe
          reportOne();
          continue;
        }
        final raf = openFiles.putIfAbsent(
          entry.zipPath,
          () => File(entry.zipPath).openSync(mode: FileMode.read),
        );
        final bytes = readZipEntryBytesSync(raf, entry, lfhScratch: lfhScratch);
        if (item.kind == HealthFileKind.hcSqlite) {
          final outPath = '${req.tempDirPath}/hc_temp_${req.workerId}_${dbCounter++}.db';
          File(outPath).writeAsBytesSync(bytes, flush: true);
          extractedDbs.add(outPath);
        } else {
          final text = utf8.decode(bytes, allowMalformed: true);
          _dispatchText(item.kind, text, entry.entryPath, baseName, dataset);
        }
      } catch (_) {
        // Skip individual malformed files without failing the archive
      }
      reportOne();
    }

    for (final item in req.looseItems) {
      try {
        final file = File(item.path);
        if (_exceedsEntrySizeCap(item.kind, file.lengthSync())) {
          reportOne();
          continue;
        }
        final text = file.readAsStringSync();
        _dispatchText(item.kind, text, item.path, _baseName(item.path), dataset);
      } catch (_) {
        // Skip unreadable file
      }
      reportOne();
    }
  } finally {
    for (final raf in openFiles.values) {
      try {
        raf.closeSync();
      } catch (_) {}
    }
  }

  if (sinceLastReport > 0) {
    req.sendPort.send(sinceLastReport);
  }
  req.sendPort.send(_WorkerResult(req.workerId, dataset, extractedDbs));
}

class _WorkPlan {
  const _WorkPlan({
    required this.zipItems,
    required this.looseItems,
    required this.directDbPaths,
    required this.sampleEntries,
  });

  final List<_ZipWorkItem> zipItems;
  final List<_LooseWorkItem> looseItems;
  final List<String> directDbPaths;
  final List<String> sampleEntries;
}

/// Top-level wrapper so Isolate.run ONLY captures `filePaths` (never callbacks/Timers/State).
Future<_WorkPlan> _planWorkInIsolate(List<String> filePaths) {
  final pathsCopy = List<String>.of(filePaths);
  return Isolate.run(() => _planWorkSync(pathsCopy));
}

/// Scans ZIP central directories & loose file paths and builds filtered work lists.
_WorkPlan _planWorkSync(List<String> filePaths) {
  final zipItems = <_ZipWorkItem>[];
  final looseItems = <_LooseWorkItem>[];
  final directDbPaths = <String>[];
  final sampleEntries = <String>[];

  for (final path in filePaths) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.zip')) {
      try {
        final entries = listZipEntriesSync(path);
        for (final entry in entries) {
          if (sampleEntries.length < 6) {
            sampleEntries.add(entry.entryPath);
          }
          final kind = classifyHealthFile(entry.entryPath);
          if (kind != null) {
            zipItems.add(_ZipWorkItem(entry, kind));
          }
        }
      } catch (_) {
        // Skip corrupted/non-ZIP part instead of crashing entire multi-part import
        if (sampleEntries.length < 6) {
          sampleEntries.add('${_baseName(path)} (unreadable ZIP)');
        }
      }
    } else {
      if (sampleEntries.length < 6) {
        sampleEntries.add(_baseName(path));
      }
      final kind = classifyHealthFile(path);
      if (kind == null) continue;
      if (kind == HealthFileKind.hcSqlite) {
        directDbPaths.add(path);
      } else {
        looseItems.add(_LooseWorkItem(path, kind));
      }
    }
  }

  // Drop redundant per-day/raw Google Fit files if the daily summary CSV is present
  final hasSummary = zipItems.any((i) => i.kind == HealthFileKind.gfitDailySummaryCsv) ||
      looseItems.any((i) => i.kind == HealthFileKind.gfitDailySummaryCsv);

  if (hasSummary) {
    zipItems.removeWhere(
      (i) => i.kind == HealthFileKind.gfitPerDayCsv || i.kind == HealthFileKind.gfitAllDataJson,
    );
    looseItems.removeWhere(
      (i) => i.kind == HealthFileKind.gfitPerDayCsv || i.kind == HealthFileKind.gfitAllDataJson,
    );
  }

  // Sort largest uncompressed files first for optimal LPT multi-core bin packing
  zipItems.sort((a, b) => b.entry.uncompressedSize.compareTo(a.entry.uncompressedSize));

  return _WorkPlan(
    zipItems: zipItems,
    looseItems: looseItems,
    directDbPaths: directDbPaths,
    sampleEntries: sampleEntries,
  );
}

/// Synchronous single-thread parser using FastZipReader + native C zlib (also used in unit tests).
IsolateParseResult parseFilesSync(List<String> filePaths, String tempDirPath) {
  final plan = _planWorkSync(filePaths);
  final dataset = HealthDataset();
  final extractedDbs = <String>[];
  final openFiles = <String, RandomAccessFile>{};
  final lfhScratch = Uint8List(30);
  var dbCounter = 0;

  try {
    for (final item in plan.zipItems) {
      final entry = item.entry;
      final baseName = _baseName(entry.entryPath);
      try {
        if (_exceedsEntrySizeCap(item.kind, entry.uncompressedSize)) {
          continue;
        }
        final raf = openFiles.putIfAbsent(
          entry.zipPath,
          () => File(entry.zipPath).openSync(mode: FileMode.read),
        );
        final bytes = readZipEntryBytesSync(raf, entry, lfhScratch: lfhScratch);
        if (item.kind == HealthFileKind.hcSqlite) {
          final outPath = '$tempDirPath/hc_temp_${dbCounter++}.db';
          File(outPath).writeAsBytesSync(bytes, flush: true);
          extractedDbs.add(outPath);
        } else {
          final text = utf8.decode(bytes, allowMalformed: true);
          _dispatchText(item.kind, text, entry.entryPath, baseName, dataset);
        }
      } catch (_) {}
    }

    for (final item in plan.looseItems) {
      try {
        final text = File(item.path).readAsStringSync();
        _dispatchText(item.kind, text, item.path, _baseName(item.path), dataset);
      } catch (_) {}
    }
  } finally {
    for (final raf in openFiles.values) {
      try {
        raf.closeSync();
      } catch (_) {}
    }
  }

  return IsolateParseResult(dataset, extractedDbs, plan.directDbPaths, plan.sampleEntries);
}

/// Multi-core parallel Isolate parser with LPT byte-load balancing, crash/OOM exit
/// guards (so it can never hang), cooperative cancellation, and live progress.
Future<IsolateParseResult> parseFilesParallel(
  List<String> filePaths,
  String tempDirPath, {
  void Function(int done, int total)? onFileProgress,
  ImportCancelToken? cancelToken,
}) async {
  if (cancelToken?.isCancelled ?? false) throw const ImportCancelledException();

  final plan = await _planWorkInIsolate(filePaths);
  if (cancelToken?.isCancelled ?? false) throw const ImportCancelledException();

  final totalFiles = plan.zipItems.length + plan.looseItems.length;
  if (totalFiles == 0) {
    return IsolateParseResult(HealthDataset(), const [], plan.directDbPaths, plan.sampleEntries);
  }

  onFileProgress?.call(0, totalFiles);

  var totalBytes = 0;
  for (final item in plan.zipItems) {
    totalBytes += item.entry.uncompressedSize;
  }

  // Cap concurrency to 2 workers on large multi-part archives (> 40 MB uncompressed)
  // to avoid simultaneous multi-isolate RAM spikes on Android; up to 4 on smaller archives.
  final maxWorkers = (Platform.isAndroid && totalBytes > 40 * 1024 * 1024) ? 2 : 4;
  final useParallel = totalFiles >= 12 || (totalFiles >= 4 && totalBytes >= 1024 * 1024);
  final workerCount = useParallel
      ? min(maxWorkers, min(totalFiles, max(1, Platform.numberOfProcessors)))
      : 1;

  final zipShards = List.generate(workerCount, (_) => <_ZipWorkItem>[]);
  final looseShards = List.generate(workerCount, (_) => <_LooseWorkItem>[]);
  final workerLoads = List<int>.filled(workerCount, 0);

  // Greedy LPT bin-packing: assign each file (already sorted largest-first) to the lightest worker
  for (final item in plan.zipItems) {
    var bestW = 0;
    for (var w = 1; w < workerCount; w++) {
      if (workerLoads[w] < workerLoads[bestW]) bestW = w;
    }
    zipShards[bestW].add(item);
    workerLoads[bestW] += max(4096, item.entry.uncompressedSize);
  }
  // Reverse odd shards so two workers don't simultaneously decompress the largest files at t=0
  for (var w = 1; w < workerCount; w += 2) {
    zipShards[w] = zipShards[w].reversed.toList();
  }
  for (var i = 0; i < plan.looseItems.length; i++) {
    looseShards[i % workerCount].add(plan.looseItems[i]);
  }

  final reportBatchSize = totalFiles <= 80 ? 1 : 4;
  final receivePort = ReceivePort();
  final exitPort = ReceivePort();
  final errorPort = ReceivePort();
  final spawnedIsolates = <Isolate>[];
  final finishedWorkerIds = <int>{};
  var activeWorkers = 0;
  var exitedWorkers = 0;

  final merged = HealthDataset();
  final extractedDbs = <String>[];
  var filesDone = 0;
  final completer = Completer<void>();

  void cleanupPorts() {
    receivePort.close();
    exitPort.close();
    errorPort.close();
  }

  void checkAllDone() {
    if (finishedWorkerIds.length >= activeWorkers || exitedWorkers >= activeWorkers) {
      cleanupPorts();
      if (!completer.isCompleted) completer.complete();
    }
  }

  cancelToken?.onCancel(() {
    for (final iso in spawnedIsolates) {
      try {
        iso.kill(priority: Isolate.immediate);
      } catch (_) {}
    }
    cleanupPorts();
    if (!completer.isCompleted) {
      completer.completeError(const ImportCancelledException());
    }
  });

  receivePort.listen((message) {
    if (message is int) {
      filesDone = min(totalFiles, filesDone + message);
      onFileProgress?.call(filesDone, totalFiles);
    } else if (message is _WorkerResult) {
      merged.mergeFrom(message.dataset);
      extractedDbs.addAll(message.extractedDbPaths);
      finishedWorkerIds.add(message.workerId);
      checkAllDone();
    }
  });

  // Never hang if a worker Isolate crashes or is killed by Android OOM
  exitPort.listen((_) {
    exitedWorkers++;
    checkAllDone();
  });
  errorPort.listen((_) {
    // Error triggers exitPort right after; keeping listener prevents unhandled isolate exception
  });

  for (var w = 0; w < workerCount; w++) {
    if (zipShards[w].isEmpty && looseShards[w].isEmpty) continue;
    activeWorkers++;
    final iso = await Isolate.spawn(
      _workerEntry,
      _WorkerRequest(
        sendPort: receivePort.sendPort,
        workerId: w,
        zipItems: zipShards[w],
        looseItems: looseShards[w],
        tempDirPath: tempDirPath,
        reportBatchSize: reportBatchSize,
      ),
      onExit: exitPort.sendPort,
      onError: errorPort.sendPort,
    );
    spawnedIsolates.add(iso);
  }

  if (activeWorkers == 0) {
    cleanupPorts();
    return IsolateParseResult(merged, extractedDbs, plan.directDbPaths, plan.sampleEntries);
  }

  await completer.future;
  onFileProgress?.call(totalFiles, totalFiles);

  return IsolateParseResult(merged, extractedDbs, plan.directDbPaths, plan.sampleEntries);
}

void finalizeDataset(HealthDataset dataset) {
  // O(N) sliding-window workout deduplication (since workouts are sorted by startTimeMs)
  dataset.workouts.sort((a, b) => a.startTimeMs.compareTo(b.startTimeMs));
  const dupWindowMs = 3 * 60 * 1000;
  final keptWorkouts = <WorkoutRecord>[];
  for (final w in dataset.workouts) {
    WorkoutRecord? dup;
    for (var j = keptWorkouts.length - 1; j >= 0; j--) {
      final k = keptWorkouts[j];
      if (w.startTimeMs - k.startTimeMs >= dupWindowMs) break;
      if (k.date == w.date && k.name == w.name) {
        dup = k;
        break;
      }
    }
    if (dup != null) {
      if (w.calories > dup.calories) dup.calories = w.calories;
      if (w.distanceM > dup.distanceM) dup.distanceM = w.distanceM;
      if (w.durationMin > dup.durationMin) dup.durationMin = w.durationMin;
      dup.avgHr ??= w.avgHr;
      dup.maxHr ??= w.maxHr;
    } else {
      keptWorkouts.add(w);
    }
  }
  dataset.workouts
    ..clear()
    ..addAll(keptWorkouts);

  // Deduplicate sleep sessions (keep longest main sleep per date) & merge cross-part sleep scores
  final sleepByDate = <String, SleepRecord>{};
  for (final s in dataset.sleepSessions) {
    final existing = sleepByDate[s.date];
    if (existing == null || s.durationMin > existing.durationMin) {
      sleepByDate[s.date] = s;
    } else {
      existing.efficiency ??= s.efficiency;
    }
  }
  for (final s in sleepByDate.values) {
    s.efficiency ??= dataset.sleepScores[s.date];
  }
  dataset.sleepSessions
    ..clear()
    ..addAll(sleepByDate.values.toList()..sort((a, b) => a.date.compareTo(b.date)));

  // Ensure workout days exist in daily map
  for (final w in dataset.workouts) {
    final day = dataset.ensureDay(w.date);
    if (day.activeMinutes == 0 && w.durationMin > 0) {
      day.activeMinutes = w.durationMin.round();
    }
    if (day.distanceM == 0 && w.distanceM > 0) {
      day.distanceM = w.distanceM;
    }
    if (day.calories == 0 && w.calories > 0) {
      day.calories = w.calories;
    }
  }
}

/// Top-level entry point called by the UI to import Takeout ZIP(s) or individual files on-device.
Future<HealthDataset> importTakeoutFiles(
  List<String> filePaths, {
  void Function(ParseProgress)? onProgress,
  ImportCancelToken? cancelToken,
}) async {
  final partCount = filePaths.length;
  onProgress?.call(ParseProgress(
    stage: partCount > 1 ? 'Scanning $partCount Takeout parts…' : 'Opening archive on-device…',
    detail: 'Reading ZIP Central Directory',
    progress: 0.06,
  ));

  final tempDir = await getTemporaryDirectory();
  final tempDirPath = tempDir.path;

  final result = await parseFilesParallel(
    filePaths,
    tempDirPath,
    cancelToken: cancelToken,
    onFileProgress: (done, total) {
      final frac = total > 0 ? 0.08 + (done / total) * 0.78 : 0.5;
      onProgress?.call(ParseProgress(
        stage: 'Parsing $done / $total files',
        detail: '${(done * 100 / max(1, total)).round()}% complete · '
            '${partCount > 1 ? '$partCount parts · ' : ''}100% on-device',
        progress: frac,
        filesDone: done,
        filesTotal: total,
      ));
    },
  );
  if (cancelToken?.isCancelled ?? false) throw const ImportCancelledException();
  final dataset = result.dataset;

  try {
    final allDbs = [...result.directDbPaths, ...result.extractedDbPaths];
    if (allDbs.isNotEmpty) {
      onProgress?.call(const ParseProgress(
        stage: 'Reading Health Connect SQLite backup…',
        detail: 'Extracting steps, workouts & sleep',
        progress: 0.88,
      ));
      for (final dbPath in allDbs) {
        if (cancelToken?.isCancelled ?? false) throw const ImportCancelledException();
        await parseHealthConnectSqliteFile(dbPath, dataset);
      }
    }
  } finally {
    for (final tempDb in result.extractedDbPaths) {
      try {
        final f = File(tempDb);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  onProgress?.call(const ParseProgress(
    stage: 'Crunching your Wrapped insights…',
    detail: 'Calculating streaks, records & fitness aura',
    progress: 0.95,
  ));

  finalizeDataset(dataset);

  if (dataset.daily.isEmpty && dataset.workouts.isEmpty) {
    final preview = result.sampleEntries.isEmpty
        ? ''
        : '\n\nFiles seen inside archive:\n• ${result.sampleEntries.take(5).join('\n• ')}';
    throw Exception(
      'No supported Google Fit, Google Health, Fitbit, or Health Connect records were found.$preview',
    );
  }

  onProgress?.call(const ParseProgress(stage: 'Ready!', progress: 1.0));
  return dataset;
}
