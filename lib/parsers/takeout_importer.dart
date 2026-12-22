import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import '../models/health_dataset.dart';
import 'fast_zip_reader.dart';
import 'fitbit_parser.dart';
import 'google_fit_parser.dart';
import 'google_health_csv_parser.dart';
import 'health_connect_parser.dart';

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
  fitbitAzmCsv(2),
  googleHealthCsv(2);

  const HealthFileKind(this.priority);
  final int priority;
}

/// Classifies a file path to decide whether & how to parse it.
/// Returns null for unrelated Takeout files (e.g. Google Photos) so they are skipped without decompression.
HealthFileKind? classifyHealthFile(String path) {
  final norm = path.replaceAll('\\', '/');
  final lower = norm.toLowerCase();
  if (lower.contains('__macosx/')) return null;

  final base = lower.split('/').last;
  if (base.isEmpty || base.startsWith('.')) return null;

  if (!base.endsWith('.csv') &&
      !base.endsWith('.json') &&
      !base.endsWith('.tcx') &&
      !base.endsWith('.db') &&
      !base.endsWith('.sqlite')) {
    return null;
  }

  // Health Connect SQLite DB
  if (base.endsWith('.db') || base.endsWith('.sqlite')) {
    return HealthFileKind.hcSqlite;
  }

  // Google Fit Daily Activity Summary CSV
  if (base == 'daily activity metrics.csv' ||
      base == 'daily summaries.csv' ||
      (lower.contains('daily activity metrics') &&
          base.endsWith('.csv') &&
          !RegExp(r'^\d{4}-\d{2}-\d{2}\.csv$').hasMatch(base))) {
    return HealthFileKind.gfitDailySummaryCsv;
  }

  // Google Fit per-day CSV (YYYY-MM-DD.csv)
  if (lower.contains('daily activity metrics') &&
      RegExp(r'^\d{4}-\d{2}-\d{2}\.csv$').hasMatch(base)) {
    return HealthFileKind.gfitPerDayCsv;
  }

  // Google Fit All Sessions JSON
  if (lower.contains('all sessions/') && base.endsWith('.json')) {
    return HealthFileKind.gfitSessionJson;
  }

  // Google Fit Activities TCX
  if (base.endsWith('.tcx')) {
    return HealthFileKind.gfitTcx;
  }

  // Google Fit All Data raw/derived JSONs
  if (base.endsWith('.json') &&
      (base.startsWith('derived_com.google.') || base.startsWith('raw_com.google.')) &&
      (base.contains('step_count') ||
          base.contains('distance') ||
          base.contains('calories') ||
          base.contains('heart_rate'))) {
    return HealthFileKind.gfitAllDataJson;
  }

  // Fitbit / Google Health JSON exports (both "-" and "_" styles)
  if (base.endsWith('.json')) {
    if (RegExp(r'^(activities[-_])?steps[-_].*\.json$').hasMatch(base)) {
      return HealthFileKind.fitbitStepsJson;
    }
    if (RegExp(r'^exercise[-_].*\.json$').hasMatch(base)) {
      return HealthFileKind.fitbitExerciseJson;
    }
    if (RegExp(r'^sleep[-_].*\.json$').hasMatch(base)) {
      return HealthFileKind.fitbitSleepJson;
    }
    if (RegExp(r'^(activities[-_])?distance[-_].*\.json$').hasMatch(base)) {
      return HealthFileKind.fitbitDistanceJson;
    }
    if (RegExp(r'^(activities[-_])?calories[-_].*\.json$').hasMatch(base)) {
      return HealthFileKind.fitbitCaloriesJson;
    }
    if (RegExp(r'^resting[-_]heart[-_]rate[-_].*\.json$').hasMatch(base)) {
      return HealthFileKind.fitbitRhrJson;
    }
    if (RegExp(r'^(moderately|very)[-_]active[-_]minutes[-_].*\.json$').hasMatch(base)) {
      return HealthFileKind.fitbitActiveMinJson;
    }
  }

  // Modern Google Health `_GoogleData` & Fitbit CSV exports
  if (base.endsWith('.csv')) {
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
        lower.contains('_googledata/') ||
        lower.contains('google health/')) {
      if (base.contains('heart_rate') && !base.contains('resting')) {
        return null;
      }
      return HealthFileKind.googleHealthCsv;
    }
  }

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
  });

  final SendPort sendPort;
  final int workerId;
  final List<_ZipWorkItem> zipItems;
  final List<_LooseWorkItem> looseItems;
  final String tempDirPath;
}

class _WorkerResult {
  const _WorkerResult(this.dataset, this.extractedDbPaths);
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
  var dbCounter = 0;
  var sinceLastReport = 0;

  void reportOne() {
    sinceLastReport++;
    if (sinceLastReport >= 6) {
      req.sendPort.send(sinceLastReport);
      sinceLastReport = 0;
    }
  }

  try {
    for (final item in req.zipItems) {
      final entry = item.entry;
      final baseName = entry.entryPath.split('/').last;
      try {
        final raf = openFiles.putIfAbsent(
          entry.zipPath,
          () => File(entry.zipPath).openSync(mode: FileMode.read),
        );
        final bytes = readZipEntryBytesSync(raf, entry);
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
        final text = File(item.path).readAsStringSync();
        final baseName = item.path.replaceAll('\\', '/').split('/').last;
        _dispatchText(item.kind, text, item.path, baseName, dataset);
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
  req.sendPort.send(_WorkerResult(dataset, extractedDbs));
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
    } else {
      if (sampleEntries.length < 6) {
        sampleEntries.add(path.replaceAll('\\', '/').split('/').last);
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

  zipItems.sort((a, b) => a.kind.priority.compareTo(b.kind.priority));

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
  var dbCounter = 0;

  try {
    for (final item in plan.zipItems) {
      final entry = item.entry;
      final baseName = entry.entryPath.split('/').last;
      try {
        final raf = openFiles.putIfAbsent(
          entry.zipPath,
          () => File(entry.zipPath).openSync(mode: FileMode.read),
        );
        final bytes = readZipEntryBytesSync(raf, entry);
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
        final baseName = item.path.replaceAll('\\', '/').split('/').last;
        _dispatchText(item.kind, text, item.path, baseName, dataset);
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

/// Multi-core parallel Isolate parser with live file-count progress callbacks.
Future<IsolateParseResult> parseFilesParallel(
  List<String> filePaths,
  String tempDirPath, {
  void Function(int done, int total)? onFileProgress,
}) async {
  final plan = await _planWorkInIsolate(filePaths);
  final totalFiles = plan.zipItems.length + plan.looseItems.length;

  if (totalFiles == 0) {
    return IsolateParseResult(HealthDataset(), const [], plan.directDbPaths, plan.sampleEntries);
  }

  onFileProgress?.call(0, totalFiles);

  // Use up to 4 parallel workers when enough files exist to benefit from concurrency
  final workerCount = totalFiles < 12
      ? 1
      : min(4, max(1, Platform.numberOfProcessors));

  final zipShards = List.generate(workerCount, (_) => <_ZipWorkItem>[]);
  final looseShards = List.generate(workerCount, (_) => <_LooseWorkItem>[]);

  // Round-robin sharding balances file sizes across cores
  for (var i = 0; i < plan.zipItems.length; i++) {
    zipShards[i % workerCount].add(plan.zipItems[i]);
  }
  for (var i = 0; i < plan.looseItems.length; i++) {
    looseShards[i % workerCount].add(plan.looseItems[i]);
  }

  final receivePort = ReceivePort();
  var activeWorkers = 0;
  for (var w = 0; w < workerCount; w++) {
    if (zipShards[w].isEmpty && looseShards[w].isEmpty) continue;
    activeWorkers++;
    await Isolate.spawn(
      _workerEntry,
      _WorkerRequest(
        sendPort: receivePort.sendPort,
        workerId: w,
        zipItems: zipShards[w],
        looseItems: looseShards[w],
        tempDirPath: tempDirPath,
      ),
    );
  }

  final merged = HealthDataset();
  final extractedDbs = <String>[];
  var completedWorkers = 0;
  var filesDone = 0;

  final completer = Completer<void>();
  late final StreamSubscription<dynamic> sub;
  sub = receivePort.listen((message) {
    if (message is int) {
      filesDone = min(totalFiles, filesDone + message);
      onFileProgress?.call(filesDone, totalFiles);
    } else if (message is _WorkerResult) {
      merged.mergeFrom(message.dataset);
      extractedDbs.addAll(message.extractedDbPaths);
      completedWorkers++;
      if (completedWorkers >= activeWorkers) {
        sub.cancel();
        receivePort.close();
        if (!completer.isCompleted) completer.complete();
      }
    }
  });

  await completer.future;
  onFileProgress?.call(totalFiles, totalFiles);

  return IsolateParseResult(merged, extractedDbs, plan.directDbPaths, plan.sampleEntries);
}

void finalizeDataset(HealthDataset dataset) {
  // Deduplicate workouts (e.g., same workout present in Google Fit Sessions JSON and TCX)
  dataset.workouts.sort((a, b) => a.startTimeMs.compareTo(b.startTimeMs));
  final keptWorkouts = <WorkoutRecord>[];
  for (final w in dataset.workouts) {
    WorkoutRecord? dup;
    for (final k in keptWorkouts) {
      if (k.date == w.date &&
          k.name == w.name &&
          (k.startTimeMs - w.startTimeMs).abs() < 3 * 60 * 1000) {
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

  // Deduplicate sleep sessions (keep longest main sleep per date)
  final sleepByDate = <String, SleepRecord>{};
  for (final s in dataset.sleepSessions) {
    final existing = sleepByDate[s.date];
    if (existing == null || s.durationMin > existing.durationMin) {
      sleepByDate[s.date] = s;
    } else {
      existing.efficiency ??= s.efficiency;
      if (existing.deepMin == 0) existing.deepMin = s.deepMin;
      if (existing.remMin == 0) existing.remMin = s.remMin;
      if (existing.lightMin == 0) existing.lightMin = s.lightMin;
    }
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
}) async {
  onProgress?.call(const ParseProgress(
    stage: 'Opening archive on-device…',
    detail: 'Scanning ZIP directory',
    progress: 0.06,
  ));

  final tempDir = await getTemporaryDirectory();
  final tempDirPath = tempDir.path;

  final result = await parseFilesParallel(
    filePaths,
    tempDirPath,
    onFileProgress: (done, total) {
      final frac = total > 0 ? 0.08 + (done / total) * 0.78 : 0.5;
      onProgress?.call(ParseProgress(
        stage: 'Parsing $done / $total files',
        detail: '${(done * 100 / max(1, total)).round()}% complete · 100% on-device',
        progress: frac,
        filesDone: done,
        filesTotal: total,
      ));
    },
  );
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
