import 'dart:convert';

import '../models/health_dataset.dart';
import 'parse_utils.dart';

List<dynamic>? _decodeList(String text) {
  try {
    final decoded = jsonDecode(text);
    return decoded is List ? decoded : null;
  } catch (_) {
    return null;
  }
}

bool _isZeroRaw(dynamic raw) {
  if (raw == null || raw == 0 || raw == 0.0) return true;
  if (raw is String && (raw == '0' || raw == '0.0' || raw == '0.00' || raw.isEmpty)) {
    return true;
  }
  return false;
}

void parseFitbitStepsJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  final dailyTotals = <String, double>{};
  for (final item in arr) {
    if (item is! Map) continue;
    final rawVal = item['value'];
    if (_isZeroRaw(rawVal)) continue;
    final v = toDoubleSafe(rawVal);
    if (v <= 0) continue;
    final dk = toDateKey(item['dateTime']);
    if (dk == null) continue;
    dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
  }

  for (final entry in dailyTotals.entries) {
    final day = dataset.ensureDay(entry.key);
    final rounded = entry.value.round();
    if (rounded > day.steps) day.steps = rounded;
  }

  if (dailyTotals.isNotEmpty) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitDistanceJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  final dailyTotals = <String, double>{};
  for (final item in arr) {
    if (item is! Map) continue;
    final rawVal = item['value'];
    if (_isZeroRaw(rawVal)) continue;
    final v = toDoubleSafe(rawVal);
    if (v <= 0) continue;
    final dk = toDateKey(item['dateTime']);
    if (dk == null) continue;
    dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
  }

  for (final entry in dailyTotals.entries) {
    final day = dataset.ensureDay(entry.key);
    final raw = entry.value;
    // Classic Fitbit stores centimeters (> 100k/day); newer exports may use km (< 200) or meters.
    final meters = raw > 100000
        ? raw / 100.0
        : raw < 200
            ? raw * 1000.0
            : raw;
    if (meters > day.distanceM) day.distanceM = meters;
  }

  if (dailyTotals.isNotEmpty) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitCaloriesJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  final dailyTotals = <String, double>{};
  for (final item in arr) {
    if (item is! Map) continue;
    final rawVal = item['value'];
    if (_isZeroRaw(rawVal)) continue;
    final v = toDoubleSafe(rawVal);
    if (v <= 0) continue;
    final dk = toDateKey(item['dateTime']);
    if (dk == null) continue;
    dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
  }

  for (final entry in dailyTotals.entries) {
    final day = dataset.ensureDay(entry.key);
    if (entry.value > day.calories) day.calories = entry.value;
  }

  if (dailyTotals.isNotEmpty) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitActiveMinutesJson(String text, String fileName, HealthDataset dataset) {
  final lower = fileName.toLowerCase();
  if (lower.contains('sedentary') || lower.contains('lightly')) return;

  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  var added = 0;
  for (final item in arr) {
    if (item is! Map) continue;
    final rawVal = item['value'];
    if (_isZeroRaw(rawVal)) continue;
    final v = toIntSafe(rawVal);
    if (v <= 0) continue;
    final dk = toDateKey(item['dateTime']);
    if (dk == null) continue;
    dataset.ensureDay(dk).activeMinutes += v;
    added++;
  }

  if (added > 0) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitAzmCsv(String text, HealthDataset dataset) {
  if (text.isEmpty) return;

  final dailyTotals = <String, int>{};
  scanFastTwoColumnCsv(
    text,
    dateCandidates: const ['date_time', 'timestamp', 'date'],
    valueCandidates: const ['total_minutes', 'active_zone_minutes', 'value'],
    onRow: (dateStr, valStr) {
      if (isZeroOrEmptyValue(valStr)) return;
      final mins = toIntSafe(valStr);
      if (mins <= 0) return;
      final dk = toDateKey(dateStr);
      if (dk == null) return;
      dailyTotals[dk] = (dailyTotals[dk] ?? 0) + mins;
    },
  );

  for (final entry in dailyTotals.entries) {
    final day = dataset.ensureDay(entry.key);
    if (entry.value > day.heartPoints) day.heartPoints = entry.value;
    if (entry.value > day.activeMinutes) day.activeMinutes = entry.value;
  }

  if (dailyTotals.isNotEmpty) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitExerciseJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  var added = 0;
  for (final ex in arr) {
    if (ex is! Map) continue;
    final name = normalizeActivityName((ex['activityName'] ?? ex['activityTypeName'])?.toString());
    if (name == null) continue;

    final startDt = parseTimestamp(ex['startTime'] ?? ex['originalStartTime']);
    final dk = toDateKey(startDt ?? ex['startTime']);
    if (dk == null) continue;

    final durationMs = toDoubleSafe(ex['activeDuration'] ?? ex['duration'] ?? ex['originalDuration']);
    final durationMin = durationMs / 60000.0;
    if (durationMin < 1) continue;

    var distanceM = 0.0;
    final rawDist = toDoubleSafe(ex['distance']);
    if (rawDist > 0) {
      final unit = (ex['distanceUnit'] ?? 'Kilometer').toString().toLowerCase();
      if (unit.contains('mile')) {
        distanceM = rawDist * 1609.344;
      } else if (unit.contains('kilometer') || unit == 'km') {
        distanceM = rawDist * 1000.0;
      } else {
        distanceM = rawDist;
      }
    }

    final calories = toDoubleSafe(ex['calories']);
    final avgHr = toDoubleSafe(ex['averageHeartRate']);

    dataset.workouts.add(WorkoutRecord(
      id: 'fitbit-ex-${ex['logId'] ?? '$dk-${startDt?.millisecondsSinceEpoch ?? 0}-$name'}',
      name: name,
      date: dk,
      startTimeMs: startDt?.millisecondsSinceEpoch ?? 0,
      durationMin: durationMin,
      calories: calories,
      distanceM: distanceM,
      avgHr: (avgHr > 30 && avgHr < 230) ? avgHr : null,
      source: 'Fitbit',
    ));
    added++;
  }

  if (added > 0) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitSleepJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  var added = 0;
  for (final s in arr) {
    if (s is! Map) continue;
    final dk = toDateKey(s['dateOfSleep'] ?? s['endTime'] ?? s['startTime']);
    if (dk == null) continue;

    var minsAsleep = toDoubleSafe(s['minutesAsleep']);
    if (minsAsleep <= 0) {
      minsAsleep = toDoubleSafe(s['duration']) / 60000.0;
    }
    if (minsAsleep < 60 || minsAsleep > 1440) continue;

    final startDt = parseTimestamp(s['startTime']);
    final levels = s['levels'];
    final summary = (levels is Map && levels['summary'] is Map) ? levels['summary'] as Map : const {};
    final deepMin = toIntSafe((summary['deep'] is Map) ? summary['deep']['minutes'] : 0);
    final remMin = toIntSafe((summary['rem'] is Map) ? summary['rem']['minutes'] : 0);
    final lightMin = toIntSafe((summary['light'] is Map) ? summary['light']['minutes'] : 0);
    final eff = toIntSafe(s['efficiency']);

    final day = dataset.ensureDay(dk);
    if (minsAsleep.round() > day.sleepMinutes) {
      day.sleepMinutes = minsAsleep.round();
    }

    dataset.sleepSessions.add(SleepRecord(
      date: dk,
      durationMin: minsAsleep.round(),
      efficiency: eff > 0 ? eff : null,
      deepMin: deepMin,
      remMin: remMin,
      lightMin: lightMin,
      startHour: startDt != null ? startDt.hour + startDt.minute / 60.0 : null,
    ));
    added++;
  }

  if (added > 0) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitRestingHrJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  var added = 0;
  for (final item in arr) {
    if (item is! Map) continue;
    final valObj = item['value'];
    final bpm = toDoubleSafe(valObj is Map ? valObj['value'] : valObj);
    if (bpm < 30 || bpm > 150) continue;
    final dk = toDateKey(item['dateTime'] ?? (valObj is Map ? valObj['date'] : null));
    if (dk == null) continue;
    dataset.ensureDay(dk).restingHr.add(bpm);
    added++;
  }

  if (added > 0) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitGenericCsv(String text, String fileName, HealthDataset dataset) {
  final rows = parseCsv(text);
  if (rows.isEmpty) return;

  final lower = fileName.toLowerCase();
  var added = 0;

  if (lower.contains('step')) {
    final dailyTotals = <String, double>{};
    for (final r in rows) {
      final dk = toDateKey(r['timestamp'] ?? r['date'] ?? r['date_time'] ?? r['start_time']);
      final v = toDoubleSafe(r['steps'] ?? r['count'] ?? r['value']);
      if (dk == null || v <= 0) continue;
      dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
    }
    for (final entry in dailyTotals.entries) {
      final day = dataset.ensureDay(entry.key);
      if (entry.value.round() > day.steps) day.steps = entry.value.round();
      added++;
    }
  } else if (lower.contains('sleep_score')) {
    for (final r in rows) {
      final dk = toDateKey(r['timestamp'] ?? r['date']);
      final score = toIntSafe(r['overall_score']);
      if (dk == null || score <= 0) continue;
      for (final s in dataset.sleepSessions) {
        if (s.date == dk && s.efficiency == null) {
          s.efficiency = score;
          added++;
          break;
        }
      }
    }
  }

  if (added > 0) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}
