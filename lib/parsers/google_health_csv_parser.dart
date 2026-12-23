import 'dart:convert';

import '../models/health_dataset.dart';
import 'parse_utils.dart';

/// Parses modern Google Health Takeout `_GoogleData` CSV files using zero-Map fast scanning
/// on high-volume minute-by-minute files (`steps`, `distance`, `calories`, `resting_heart_rate`, `active_minutes`).
void parseGoogleHealthMetricCsv(String text, String path, HealthDataset dataset) {
  if (text.isEmpty) return;

  final lowerPath = path.contains('\\') ? path.replaceAll('\\', '/').toLowerCase() : path.toLowerCase();
  final slashIdx = lowerPath.lastIndexOf('/');
  final base = slashIdx == -1 ? lowerPath : lowerPath.substring(slashIdx + 1);
  final sourceLabel = lowerPath.contains('fitbit') ? 'Fitbit' : 'Google Health';

  // 1. Steps CSV (fast zero-allocation scanner)
  if (base.contains('step') || lowerPath.contains('/steps/')) {
    final dailyTotals = <String, double>{};
    scanFastTwoColumnCsv(
      text,
      dateCandidates: const ['timestamp', 'datetime', 'date_time', 'start_time', 'start time', 'date'],
      valueCandidates: const ['steps', 'step count', 'step_count', 'count', 'value'],
      onRow: (dateStr, valStr) {
        if (isZeroOrEmptyValue(valStr)) return;
        final v = toDoubleSafe(valStr);
        if (v <= 0) return;
        final dk = toDateKey(dateStr);
        if (dk == null) return;
        dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
      },
    );
    if (dailyTotals.isNotEmpty) {
      for (final e in dailyTotals.entries) {
        final day = dataset.ensureDay(e.key);
        final rounded = e.value.round();
        if (rounded > day.steps) day.steps = rounded;
      }
      dataset.sources.add(sourceLabel);
      dataset.filesParsed++;
    }
    return;
  }

  // 2. Distance CSV (fast zero-allocation scanner)
  if (base.contains('distance') || lowerPath.contains('/distance/')) {
    final dailyTotals = <String, double>{};
    scanFastTwoColumnCsv(
      text,
      dateCandidates: const ['timestamp', 'datetime', 'date_time', 'start_time', 'date'],
      valueCandidates: const ['distance (m)', 'distance_meters', 'distance', 'value'],
      onRow: (dateStr, valStr) {
        if (isZeroOrEmptyValue(valStr)) return;
        final v = toDoubleSafe(valStr);
        if (v <= 0) return;
        final dk = toDateKey(dateStr);
        if (dk == null) return;
        dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
      },
    );
    if (dailyTotals.isNotEmpty) {
      for (final e in dailyTotals.entries) {
        final day = dataset.ensureDay(e.key);
        final raw = e.value;
        final meters = raw > 100000
            ? raw / 100.0
            : raw < 120
                ? raw * 1000.0
                : raw;
        if (meters > day.distanceM) day.distanceM = meters;
      }
      dataset.sources.add(sourceLabel);
      dataset.filesParsed++;
    }
    return;
  }

  // 3. Calories CSV (fast zero-allocation scanner)
  if (base.contains('calor') || lowerPath.contains('/calories/')) {
    final dailyTotals = <String, double>{};
    scanFastTwoColumnCsv(
      text,
      dateCandidates: const ['timestamp', 'datetime', 'date_time', 'start_time', 'date'],
      valueCandidates: const ['calories (kcal)', 'calories_burned', 'calories', 'energy', 'value'],
      onRow: (dateStr, valStr) {
        if (isZeroOrEmptyValue(valStr)) return;
        final v = toDoubleSafe(valStr);
        if (v <= 0) return;
        final dk = toDateKey(dateStr);
        if (dk == null) return;
        dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
      },
    );
    if (dailyTotals.isNotEmpty) {
      for (final e in dailyTotals.entries) {
        final day = dataset.ensureDay(e.key);
        if (e.value > day.calories) day.calories = e.value;
      }
      dataset.sources.add(sourceLabel);
      dataset.filesParsed++;
    }
    return;
  }

  // 4. Resting Heart Rate CSV (fast zero-allocation scanner)
  if (base.contains('resting_heart_rate') || lowerPath.contains('resting heart rate')) {
    var added = 0;
    scanFastTwoColumnCsv(
      text,
      dateCandidates: const ['timestamp', 'datetime', 'date_time', 'date'],
      valueCandidates: const ['beats per minute', 'beats_per_minute', 'bpm', 'resting_heart_rate', 'value'],
      onRow: (dateStr, valStr) {
        if (isZeroOrEmptyValue(valStr)) return;
        final bpm = toDoubleSafe(valStr);
        if (bpm < 30 || bpm > 150) return;
        final dk = toDateKey(dateStr);
        if (dk == null) return;
        dataset.ensureDay(dk).addRestingHr(bpm);
        added++;
      },
    );
    if (added > 0) {
      dataset.sources.add(sourceLabel);
      dataset.filesParsed++;
    }
    return;
  }

  // 5. Active Minutes / Heart Points CSV (fast zero-allocation scanner)
  if (base.contains('active') || base.contains('move_minutes') || base.contains('heart_points')) {
    final dailyTotals = <String, int>{};
    scanFastTwoColumnCsv(
      text,
      dateCandidates: const ['timestamp', 'datetime', 'date_time', 'date'],
      valueCandidates: const ['total_minutes', 'active_zone_minutes', 'active_minutes', 'minutes', 'value'],
      onRow: (dateStr, valStr) {
        if (isZeroOrEmptyValue(valStr)) return;
        final v = toIntSafe(valStr);
        if (v <= 0) return;
        final dk = toDateKey(dateStr);
        if (dk == null) return;
        dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
      },
    );
    if (dailyTotals.isNotEmpty) {
      final isZoneOrHeart = base.contains('zone') || base.contains('heart');
      for (final e in dailyTotals.entries) {
        final day = dataset.ensureDay(e.key);
        if (e.value > day.activeMinutes) day.activeMinutes = e.value;
        if (isZoneOrHeart && e.value > day.heartPoints) {
          day.heartPoints = e.value;
        }
      }
      dataset.sources.add(sourceLabel);
      dataset.filesParsed++;
    }
    return;
  }

  // 6. Exercise / Workouts CSV (smaller multi-column files -> RFC-4180 parser + O(1) header resolution)
  if (base.contains('exercise') || base.contains('workout') || lowerPath.contains('/exercise/')) {
    final rows = parseCsv(text);
    if (rows.isEmpty) return;

    final resolver = CsvColumnResolver(rows.first.keys);
    final typeCols = resolver.resolveKeys(
      const ['activity_type', 'activity_name', 'exercise_type', 'activity', 'sport', 'title', 'name'],
    );
    final startCols = resolver.resolveKeys(const ['start_time', 'start time', 'start', 'timestamp', 'date']);
    final endCols = resolver.resolveKeys(const ['end_time', 'end time', 'end']);
    final dateCols = resolver.resolveKeys(const ['date', 'start_time']);
    final durMsCols = resolver.resolveKeys(const ['duration_ms', 'active_duration_ms', 'duration (ms)']);
    final durCols = resolver.resolveKeys(const ['duration_minutes', 'duration (min)', 'duration_sec', 'duration']);
    final calCols = resolver.resolveKeys(const ['calories_burned', 'calories (kcal)', 'calories']);
    final distCols = resolver.resolveKeys(const ['distance (m)', 'distance_meters', 'distance']);
    final hrCols = resolver.resolveKeys(const ['average_heart_rate', 'avg_heart_rate', 'avg_hr']);

    var added = 0;
    for (final r in rows) {
      final name = normalizeActivityName(CsvColumnResolver.pick(r, typeCols));
      if (name == null) continue;

      final startDt = parseTimestamp(CsvColumnResolver.pick(r, startCols));
      final endDt = parseTimestamp(CsvColumnResolver.pick(r, endCols));
      final dk = toDateKey(startDt ?? CsvColumnResolver.pick(r, dateCols));
      if (dk == null) continue;

      var durMin = 0.0;
      final durMs = toDoubleSafe(CsvColumnResolver.pick(r, durMsCols));
      if (durMs > 0) {
        durMin = durMs / 60000.0;
      } else {
        final rawDur = toDoubleSafe(CsvColumnResolver.pick(r, durCols));
        if (rawDur > 10000) {
          durMin = rawDur / 60000.0;
        } else if (rawDur > 600) {
          durMin = rawDur / 60.0;
        } else if (rawDur > 0) {
          durMin = rawDur;
        } else if (startDt != null && endDt != null) {
          durMin = endDt.difference(startDt).inMilliseconds / 60000.0;
        }
      }
      if (durMin < 1) continue;

      final calories = toDoubleSafe(CsvColumnResolver.pick(r, calCols));
      final dist = toDoubleSafe(CsvColumnResolver.pick(r, distCols));
      final distM = dist > 0 && dist < 100 ? dist * 1000.0 : dist;
      final avgHr = toDoubleSafe(CsvColumnResolver.pick(r, hrCols));
      final startMs = startDt?.millisecondsSinceEpoch ?? 0;

      dataset.workouts.add(WorkoutRecord(
        id: 'gh-csv-$dk-${startMs != 0 ? startMs : added}-$name',
        name: name,
        date: dk,
        startTimeMs: startMs,
        durationMin: durMin,
        calories: calories,
        distanceM: distM,
        avgHr: (avgHr > 30 && avgHr < 230) ? avgHr : null,
        source: sourceLabel,
      ));
      added++;
    }
    if (added > 0) {
      dataset.sources.add(sourceLabel);
      dataset.filesParsed++;
    }
    return;
  }

  // 7. Sleep CSV
  if (base.contains('sleep') || lowerPath.contains('/sleep')) {
    final rows = parseCsv(text);
    if (rows.isEmpty) return;

    final resolver = CsvColumnResolver(rows.first.keys);
    var added = 0;
    if (base.contains('sleep_score')) {
      final dateCols = resolver.resolveKeys(const ['timestamp', 'date']);
      final scoreCols = resolver.resolveKeys(const ['overall_score', 'score']);
      // Build O(1) lookup index instead of O(N^2) linear scans over sleepSessions
      final sleepByDate = <String, SleepRecord>{};
      for (final s in dataset.sleepSessions) {
        if (s.efficiency == null) {
          sleepByDate.putIfAbsent(s.date, () => s);
        }
      }
      for (final r in rows) {
        final dk = toDateKey(CsvColumnResolver.pick(r, dateCols));
        final score = toIntSafe(CsvColumnResolver.pick(r, scoreCols));
        if (dk == null || score <= 0) continue;
        final session = sleepByDate[dk];
        if (session != null && session.efficiency == null) {
          session.efficiency = score;
          added++;
        }
      }
    } else {
      final startCols = resolver.resolveKeys(const ['start_time', 'start time', 'bedtime']);
      final endCols = resolver.resolveKeys(const ['end_time', 'end time', 'wake_time']);
      final dateCols = resolver.resolveKeys(const ['date_of_sleep', 'date', 'timestamp']);
      final minsCols = resolver.resolveKeys(
        const ['minutes_asleep', 'minutesasleep', 'duration_minutes', 'sleep_minutes'],
      );
      final durCols = resolver.resolveKeys(const ['duration_ms', 'duration']);
      final effCols = resolver.resolveKeys(const ['efficiency', 'overall_score']);

      for (final r in rows) {
        final startDt = parseTimestamp(CsvColumnResolver.pick(r, startCols));
        final endDt = parseTimestamp(CsvColumnResolver.pick(r, endCols));
        final dk = toDateKey(endDt ?? startDt ?? CsvColumnResolver.pick(r, dateCols));
        if (dk == null) continue;

        var mins = toDoubleSafe(CsvColumnResolver.pick(r, minsCols));
        if (mins <= 0) {
          final durMs = toDoubleSafe(CsvColumnResolver.pick(r, durCols));
          if (durMs > 100000) {
            mins = durMs / 60000.0;
          } else if (durMs > 0 && durMs <= 1440) {
            mins = durMs;
          } else if (startDt != null && endDt != null) {
            mins = endDt.difference(startDt).inMilliseconds / 60000.0;
          }
        }
        if (mins < 60 || mins > 1440) continue;

        final eff = toIntSafe(CsvColumnResolver.pick(r, effCols));
        final roundedMin = mins.round();
        final day = dataset.ensureDay(dk);
        if (roundedMin > day.sleepMinutes) day.sleepMinutes = roundedMin;

        dataset.sleepSessions.add(SleepRecord(
          date: dk,
          durationMin: roundedMin,
          efficiency: eff > 0 ? eff : null,
        ));
        added++;
      }
    }
    if (added > 0) {
      dataset.sources.add(sourceLabel);
      dataset.filesParsed++;
    }
  }
}

/// Parses Google Fit `All Data/derived_com.google.*.json` and `raw_com.google.*.json`
/// as a fallback when summary CSVs aren't included in a Google Fit / Google Health Takeout.
void parseGoogleFitAllDataJson(String text, String fileName, HealthDataset dataset) {
  final lower = fileName.toLowerCase();
  final isSteps = lower.contains('step_count');
  final isDist = lower.contains('distance');
  final isCals = lower.contains('calories');
  if (!isSteps && !isDist && !isCals) return;

  dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    return;
  }
  if (decoded is! Map) return;
  final points = decoded['Data Points'] ?? decoded['point'];
  if (points is! List || points.isEmpty) return;

  final dailyTotals = <String, double>{};
  for (var i = 0; i < points.length; i++) {
    final p = points[i];
    if (p is! Map) continue;
    final vals = p['fitValue'] ?? p['value'];
    if (vals is! List || vals.isEmpty) continue;
    final first = vals.first;
    if (first is! Map) continue;
    final inner = first['value'] is Map ? first['value'] as Map : first;
    final numVal = toDoubleSafe(inner['intVal'] ?? inner['fpVal']);
    if (numVal <= 0) continue;

    final dk = toDateKey(p['startTimeNanos'] ?? p['endTimeNanos']);
    if (dk == null) continue;
    dailyTotals[dk] = (dailyTotals[dk] ?? 0) + numVal;
  }

  if (dailyTotals.isEmpty) return;

  if (isSteps) {
    for (final e in dailyTotals.entries) {
      final day = dataset.ensureDay(e.key);
      final rounded = e.value.round();
      if (rounded > day.steps) day.steps = rounded;
    }
  } else if (isDist) {
    for (final e in dailyTotals.entries) {
      final day = dataset.ensureDay(e.key);
      if (e.value > day.distanceM) day.distanceM = e.value;
    }
  } else if (isCals) {
    for (final e in dailyTotals.entries) {
      final day = dataset.ensureDay(e.key);
      if (e.value > day.calories) day.calories = e.value;
    }
  }

  dataset.sources.add('Google Fit');
  dataset.filesParsed++;
}
