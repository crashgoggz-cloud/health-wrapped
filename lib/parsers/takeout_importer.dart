import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';

import '../models/health_dataset.dart';
import 'fitbit_parser.dart';
import 'google_fit_parser.dart';
import 'health_connect_parser.dart';

enum HealthFileKind {
  hcSqlite(1),
  gfitDailySummaryCsv(1),
  gfitPerDayCsv(3),
  gfitSessionJson(2),
  gfitTcx(2),
  fitbitStepsJson(2),
  fitbitExerciseJson(1),
  fitbitSleepJson(2),
  fitbitDistanceJson(2),
  fitbitCaloriesJson(2),
  fitbitRhrJson(2),
  fitbitActiveMinJson(2),
  fitbitAzmCsv(2),
  fitbitCsv(2);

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

  // Health Connect SQLite DB
  if (base.endsWith('.db') && (lower.contains('health') || base.contains('health_connect'))) {
    return HealthFileKind.hcSqlite;
  }

  // Google Fit Daily Activity Summary CSV
  if (base == 'daily activity metrics.csv' ||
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

  // Fitbit JSON exports
  if (base.endsWith('.json')) {
    if (RegExp(r'^steps-.*\.json$').hasMatch(base)) return HealthFileKind.fitbitStepsJson;
    if (RegExp(r'^exercise-.*\.json$').hasMatch(base)) return HealthFileKind.fitbitExerciseJson;
    if (RegExp(r'^sleep-.*\.json$').hasMatch(base)) return HealthFileKind.fitbitSleepJson;
    if (RegExp(r'^distance-.*\.json$').hasMatch(base)) return HealthFileKind.fitbitDistanceJson;
    if (RegExp(r'^calories-.*\.json$').hasMatch(base)) return HealthFileKind.fitbitCaloriesJson;
    if (RegExp(r'^resting_heart_rate-.*\.json$').hasMatch(base)) return HealthFileKind.fitbitRhrJson;
    if (RegExp(r'^(moderately|very)_active_minutes-.*\.json$').hasMatch(base)) {
      return HealthFileKind.fitbitActiveMinJson;
    }
  }

  // Fitbit CSV exports
  if (base.endsWith('.csv')) {
    if (base.contains('active_zone_minutes')) return HealthFileKind.fitbitAzmCsv;
    if (base.contains('sleep_score')) return HealthFileKind.fitbitCsv;
    if (lower.contains('fitbit') && base.contains('step')) return HealthFileKind.fitbitCsv;
  }

  return null;
}

class _IsolateParseResult {
  _IsolateParseResult(this.dataset, this.extractedDbPaths, this.directDbPaths);
  final HealthDataset dataset;
  final List<String> extractedDbPaths; // Temp files to clean up after sqflite read
  final List<String> directDbPaths;
}

void _dispatchText(HealthFileKind kind, String text, String baseName, HealthDataset dataset) {
  switch (kind) {
    case HealthFileKind.gfitDailySummaryCsv:
      parseGoogleFitDailySummaryCsv(text, dataset);
    case HealthFileKind.gfitPerDayCsv:
      parseGoogleFitPerDayCsv(text, baseName, dataset);
    case HealthFileKind.gfitSessionJson:
      parseGoogleFitSessionJson(text, dataset);
    case HealthFileKind.gfitTcx:
      parseGoogleFitTcx(text, dataset);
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
    case HealthFileKind.fitbitCsv:
      parseFitbitGenericCsv(text, baseName, dataset);
    case HealthFileKind.hcSqlite:
      break;
  }
}

/// Runs pure-Dart ZIP / CSV / JSON / TCX parsing (safe to execute in a background Isolate).
_IsolateParseResult parseFilesSync(List<String> filePaths, String tempDirPath) {
  final dataset = HealthDataset();
  final extractedDbPaths = <String>[];
  final directDbPaths = <String>[];
  var dbCounter = 0;

  for (final path in filePaths) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.zip')) {
      final input = InputFileStream(path);
      try {
        final archive = ZipDecoder().decodeBuffer(input);
        final matched = <({ArchiveFile file, HealthFileKind kind})>[];
        for (final entry in archive.files) {
          if (!entry.isFile) continue;
          final kind = classifyHealthFile(entry.name);
          if (kind != null) {
            matched.add((file: entry, kind: kind));
          }
        }

        matched.sort((a, b) => a.kind.priority.compareTo(b.kind.priority));
        final hasSummary = matched.any((m) => m.kind == HealthFileKind.gfitDailySummaryCsv);

        for (final item in matched) {
          if (hasSummary && item.kind == HealthFileKind.gfitPerDayCsv) continue;
          final entry = item.file;
          final baseName = entry.name.replaceAll('\\', '/').split('/').last;

          try {
            if (item.kind == HealthFileKind.hcSqlite) {
              final outPath = '$tempDirPath/hc_temp_${dbCounter++}.db';
              final outStream = OutputFileStream(outPath);
              entry.writeContent(outStream);
              outStream.closeSync();
              extractedDbPaths.add(outPath);
            } else {
              final bytes = entry.content as List<int>;
              final text = utf8.decode(bytes, allowMalformed: true);
              _dispatchText(item.kind, text, baseName, dataset);
            }
          } catch (_) {
            // Skip malformed individual files without aborting the whole archive
          }
        }
      } finally {
        input.closeSync();
      }
    } else {
      final kind = classifyHealthFile(path);
      if (kind == null) continue;
      if (kind == HealthFileKind.hcSqlite) {
        directDbPaths.add(path);
      } else {
        try {
          final text = File(path).readAsStringSync();
          final baseName = path.replaceAll('\\', '/').split('/').last;
          _dispatchText(kind, text, baseName, dataset);
        } catch (_) {
          // ignore unreadable file
        }
      }
    }
  }

  return _IsolateParseResult(dataset, extractedDbPaths, directDbPaths);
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
    stage: 'Scanning archive on-device…',
    detail: '100% private — nothing leaves your phone',
    progress: 0.2,
  ));

  final tempDir = await getTemporaryDirectory();
  final tempDirPath = tempDir.path;

  final result = await Isolate.run(() => parseFilesSync(filePaths, tempDirPath));
  final dataset = result.dataset;

  try {
    final allDbs = [...result.directDbPaths, ...result.extractedDbPaths];
    if (allDbs.isNotEmpty) {
      onProgress?.call(const ParseProgress(
        stage: 'Reading Health Connect SQLite backup…',
        detail: 'Extracting steps, workouts & sleep',
        progress: 0.72,
      ));
      for (final dbPath in allDbs) {
        await parseHealthConnectSqliteFile(dbPath, dataset);
      }
    }
  } finally {
    // Always delete temporary extracted SQLite files immediately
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
    progress: 0.92,
  ));

  finalizeDataset(dataset);

  if (dataset.daily.isEmpty && dataset.workouts.isEmpty) {
    throw Exception(
      'No supported Google Fit, Fitbit, or Health Connect records were found in the selected file(s).',
    );
  }

  onProgress?.call(const ParseProgress(stage: 'Ready!', progress: 1.0));
  return dataset;
}
