import 'dart:convert';

import '../models/health_dataset.dart';
import 'parse_utils.dart';

String _col(Map<String, String> row, List<String> candidates) {
  for (final cand in candidates) {
    for (final e in row.entries) {
      if (e.key.toLowerCase() == cand && e.value.isNotEmpty) return e.value;
    }
  }
  for (final cand in candidates) {
    for (final e in row.entries) {
      if (e.key.toLowerCase().contains(cand) && e.value.isNotEmpty) return e.value;
    }
  }
  return '';
}

/// Parses modern Google Health Takeout `_GoogleData` CSV files using zero-Map fast scanning
/// on high-volume minute-by-minute files (`steps`, `distance`, `calories`, `resting_heart_rate`, `active_minutes`).
void parseGoogleHealthMetricCsv(String text, String path, HealthDataset dataset) {
  if (text.isEmpty) return;

  final lowerPath = path.replaceAll('\\', '/').toLowerCase();
  final base = lowerPath.split('/').last;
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
        if (e.value.round() > day.steps) day.steps = e.value.round();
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
        dataset.ensureDay(dk).restingHr.add(bpm);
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
      for (final e in dailyTotals.entries) {
        final day = dataset.ensureDay(e.key);
        if (e.value > day.activeMinutes) day.activeMinutes = e.value;
        if (base.contains('zone') || base.contains('heart')) {
          if (e.value > day.heartPoints) day.heartPoints = e.value;
        }
      }
      dataset.sources.add(sourceLabel);
      dataset.filesParsed++;
    }
    return;
  }

  // 6. Exercise / Workouts CSV (smaller multi-column files -> full RFC-4180 parser)
  if (base.contains('exercise') || base.contains('workout') || lowerPath.contains('/exercise/')) {
    final rows = parseCsv(text);
    if (rows.isEmpty) return;
    var added = 0;
    for (final r in rows) {
      final rawType = _col(r, ['activity_type', 'activity_name', 'exercise_type', 'activity', 'sport', 'title', 'name']);
      final name = normalizeActivityName(rawType);
      if (name == null) continue;

      final startDt = parseTimestamp(_col(r, ['start_time', 'start time', 'start', 'timestamp', 'date']));
      final endDt = parseTimestamp(_col(r, ['end_time', 'end time', 'end']));
      final dk = toDateKey(startDt ?? _col(r, ['date', 'start_time']));
      if (dk == null) continue;

      var durMin = 0.0;
      final durMs = toDoubleSafe(_col(r, ['duration_ms', 'active_duration_ms', 'duration (ms)']));
      if (durMs > 0) {
        durMin = durMs / 60000.0;
      } else {
        final rawDur = toDoubleSafe(_col(r, ['duration_minutes', 'duration (min)', 'duration_sec', 'duration']));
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

      final calories = toDoubleSafe(_col(r, ['calories_burned', 'calories (kcal)', 'calories']));
      final dist = toDoubleSafe(_col(r, ['distance (m)', 'distance_meters', 'distance']));
      final distM = dist > 0 && dist < 100 ? dist * 1000.0 : dist;
      final avgHr = toDoubleSafe(_col(r, ['average_heart_rate', 'avg_heart_rate', 'avg_hr']));

      dataset.workouts.add(WorkoutRecord(
        id: 'gh-csv-$dk-${startDt?.millisecondsSinceEpoch ?? added}-$name',
        name: name,
        date: dk,
        startTimeMs: startDt?.millisecondsSinceEpoch ?? 0,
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
    var added = 0;
    if (base.contains('sleep_score')) {
      for (final r in rows) {
        final dk = toDateKey(_col(r, ['timestamp', 'date']));
        final score = toIntSafe(_col(r, ['overall_score', 'score']));
        if (dk == null || score <= 0) continue;
        for (final s in dataset.sleepSessions) {
          if (s.date == dk && s.efficiency == null) {
            s.efficiency = score;
            added++;
            break;
          }
        }
      }
    } else {
      for (final r in rows) {
        final startDt = parseTimestamp(_col(r, ['start_time', 'start time', 'bedtime']));
        final endDt = parseTimestamp(_col(r, ['end_time', 'end time', 'wake_time']));
        final dk = toDateKey(endDt ?? startDt ?? _col(r, ['date_of_sleep', 'date', 'timestamp']));
        if (dk == null) continue;

        var mins = toDoubleSafe(_col(r, ['minutes_asleep', 'minutesasleep', 'duration_minutes', 'sleep_minutes']));
        if (mins <= 0) {
          final durMs = toDoubleSafe(_col(r, ['duration_ms', 'duration']));
          if (durMs > 100000) {
            mins = durMs / 60000.0;
          } else if (durMs > 0 && durMs <= 1440) {
            mins = durMs;
          } else if (startDt != null && endDt != null) {
            mins = endDt.difference(startDt).inMilliseconds / 60000.0;
          }
        }
        if (mins < 60 || mins > 1440) continue;

        final eff = toIntSafe(_col(r, ['efficiency', 'overall_score']));
        final day = dataset.ensureDay(dk);
        if (mins.round() > day.sleepMinutes) day.sleepMinutes = mins.round();

        dataset.sleepSessions.add(SleepRecord(
          date: dk,
          durationMin: mins.round(),
          efficiency: eff > 0 ? eff : null,
          startHour: startDt != null ? startDt.hour + startDt.minute / 60.0 : null,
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
  dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    return;
  }
  if (decoded is! Map) return;
  final points = decoded['Data Points'] ?? decoded['point'];
  if (points is! List || points.isEmpty) return;

  final lower = fileName.toLowerCase();
  final isSteps = lower.contains('step_count');
  final isDist = lower.contains('distance');
  final isCals = lower.contains('calories');
  final isHr = lower.contains('heart_rate');
  if (!isSteps && !isDist && !isCals && !isHr) return;

  final dailyTotals = <String, double>{};
  final dailyHr = <String, List<double>>{};

  for (final p in points) {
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

    if (isHr) {
      if (numVal > 30 && numVal < 220) {
        dailyHr.putIfAbsent(dk, () => []).add(numVal);
      }
    } else {
      dailyTotals[dk] = (dailyTotals[dk] ?? 0) + numVal;
    }
  }

  var any = false;
  if (isSteps) {
    for (final e in dailyTotals.entries) {
      final day = dataset.ensureDay(e.key);
      if (e.value.round() > day.steps) day.steps = e.value.round();
      any = true;
    }
  } else if (isDist) {
    for (final e in dailyTotals.entries) {
      final day = dataset.ensureDay(e.key);
      if (e.value > day.distanceM) day.distanceM = e.value;
      any = true;
    }
  } else if (isCals) {
    for (final e in dailyTotals.entries) {
      final day = dataset.ensureDay(e.key);
      if (e.value > day.calories) day.calories = e.value;
      any = true;
    }
  } else if (isHr) {
    for (final e in dailyHr.entries) {
      final avg = e.value.reduce((a, b) => a + b) / e.value.length;
      final day = dataset.ensureDay(e.key);
      if (day.avgHr.isEmpty) day.avgHr.add(avg);
      any = true;
    }
  }

  if (any) {
    dataset.sources.add('Google Fit');
    dataset.filesParsed++;
  }
}
