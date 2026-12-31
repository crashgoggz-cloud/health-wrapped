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
  if (raw is String && isZeroOrEmptyValue(raw)) return true;
  return false;
}

/// Shared fast accumulator for Fitbit time-series JSON arrays (`steps`, `distance`, `calories`).
Map<String, double>? _accumulateFitbitSeries(String text) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return null;

  final dailyTotals = <String, double>{};
  for (var i = 0; i < arr.length; i++) {
    final item = arr[i];
    if (item is! Map) continue;
    final rawVal = item['value'];
    if (_isZeroRaw(rawVal)) continue;
    final v = toDoubleSafe(rawVal);
    if (v <= 0) continue;
    final dk = toDateKey(item['dateTime']);
    if (dk == null) continue;
    dailyTotals[dk] = (dailyTotals[dk] ?? 0) + v;
  }
  return dailyTotals.isEmpty ? null : dailyTotals;
}

void parseFitbitStepsJson(String text, HealthDataset dataset) {
  final dailyTotals = _accumulateFitbitSeries(text);
  if (dailyTotals == null) return;

  for (final entry in dailyTotals.entries) {
    final day = dataset.ensureDay(entry.key);
    final rounded = entry.value.round();
    if (rounded > day.steps) day.steps = rounded;
  }

  dataset.sources.add('Fitbit');
  dataset.filesParsed++;
}

void parseFitbitDistanceJson(String text, HealthDataset dataset) {
  final dailyTotals = _accumulateFitbitSeries(text);
  if (dailyTotals == null) return;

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

  dataset.sources.add('Fitbit');
  dataset.filesParsed++;
}

void parseFitbitCaloriesJson(String text, HealthDataset dataset) {
  final dailyTotals = _accumulateFitbitSeries(text);
  if (dailyTotals == null) return;

  for (final entry in dailyTotals.entries) {
    final day = dataset.ensureDay(entry.key);
    if (entry.value > day.calories) day.calories = entry.value;
  }

  dataset.sources.add('Fitbit');
  dataset.filesParsed++;
}

void parseFitbitActiveMinutesJson(String text, String fileName, HealthDataset dataset) {
  final lower = fileName.toLowerCase();
  if (lower.contains('sedentary') || lower.contains('lightly')) return;

  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  var added = 0;
  for (var i = 0; i < arr.length; i++) {
    final item = arr[i];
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
  for (var i = 0; i < arr.length; i++) {
    final ex = arr[i];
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
    final startMs = startDt?.millisecondsSinceEpoch ?? 0;

    dataset.workouts.add(WorkoutRecord(
      id: 'fitbit-ex-${ex['logId'] ?? '$dk-$startMs-$name'}',
      name: name,
      date: dk,
      startTimeMs: startMs,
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
  for (var i = 0; i < arr.length; i++) {
    final s = arr[i];
    if (s is! Map) continue;
    final dk = toDateKey(s['dateOfSleep'] ?? s['endTime'] ?? s['startTime']);
    if (dk == null) continue;

    var minsAsleep = toDoubleSafe(s['minutesAsleep']);
    if (minsAsleep <= 0) {
      minsAsleep = toDoubleSafe(s['duration']) / 60000.0;
    }
    if (minsAsleep < 60 || minsAsleep > 1440) continue;

    final eff = toIntSafe(s['efficiency']);
    final roundedMin = minsAsleep.round();
    final day = dataset.ensureDay(dk);
    if (roundedMin > day.sleepMinutes) {
      day.sleepMinutes = roundedMin;
    }

    dataset.sleepSessions.add(SleepRecord(
      date: dk,
      durationMin: roundedMin,
      efficiency: eff > 0 ? eff : null,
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
  for (var i = 0; i < arr.length; i++) {
    final item = arr[i];
    if (item is! Map) continue;
    final valObj = item['value'];
    final bpm = toDoubleSafe(valObj is Map ? valObj['value'] : valObj);
    if (bpm < 30 || bpm > 150) continue;
    final dk = toDateKey(item['dateTime'] ?? (valObj is Map ? valObj['date'] : null));
    if (dk == null) continue;
    dataset.ensureDay(dk).addRestingHr(bpm);
    added++;
  }

  if (added > 0) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitWeightJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  var added = 0;
  for (var i = 0; i < arr.length; i++) {
    final item = arr[i];
    if (item is! Map) continue;
    final dk = toDateKey(item['date'] ?? item['dateTime'] ?? item['time']);
    if (dk == null) continue;

    final day = dataset.ensureDay(dk);
    var rowHit = false;

    final raw = toDoubleSafe(item['weight']);
    if (raw > 0) {
      // Classic Fitbit Takeout weight-*.json stores weight in lbs (unless grams or explicit kg unit).
      final unit = (item['unit'] ?? '').toString().toLowerCase();
      final double kg;
      if (raw > 1000) {
        kg = raw / 1000.0;
      } else if (unit.contains('kg') || unit.contains('kilo')) {
        kg = raw;
      } else {
        kg = raw * 0.45359237;
      }
      if (kg >= 20 && kg <= 350) {
        day.addWeightKg(kg);
        rowHit = true;
      }
    }

    final fat = toDoubleSafe(item['fat'] ?? item['bodyFat']);
    if (fat >= 2 && fat <= 75) {
      day.addBodyFatPct(fat);
      rowHit = true;
    }

    final bmi = toDoubleSafe(item['bmi']);
    if (bmi >= 10 && bmi <= 80) {
      day.addBmi(bmi);
      rowHit = true;
    }

    if (rowHit) added++;
  }

  if (added > 0) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitVo2MaxJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  var added = 0;
  for (var i = 0; i < arr.length; i++) {
    final item = arr[i];
    if (item is! Map) continue;
    final dk = toDateKey(item['dateTime'] ?? item['date']);
    if (dk == null) continue;
    final valObj = item['value'];
    final vo2 = toDoubleSafe(
      valObj is Map
          ? (valObj['filteredDemographicVO2Max'] ?? valObj['demographicVO2Max'] ?? valObj['vo2Max'])
          : valObj,
    );
    if (vo2 >= 15 && vo2 <= 95) {
      dataset.ensureDay(dk).addVo2Max(vo2);
      added++;
    }
  }

  if (added > 0) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}

void parseFitbitFloorsJson(String text, HealthDataset dataset) {
  final dailyTotals = _accumulateFitbitSeries(text);
  if (dailyTotals == null) return;

  for (final entry in dailyTotals.entries) {
    final day = dataset.ensureDay(entry.key);
    final floors = entry.value.round();
    if (floors > day.floors) day.floors = floors;
  }

  dataset.sources.add('Fitbit');
  dataset.filesParsed++;
}

void parseFitbitWaterJson(String text, HealthDataset dataset) {
  final arr = _decodeList(text);
  if (arr == null || arr.isEmpty) return;

  final dailyTotals = <String, double>{};
  for (var i = 0; i < arr.length; i++) {
    final item = arr[i];
    if (item is! Map) continue;
    final dk = toDateKey(item['date'] ?? item['dateTime']);
    if (dk == null) continue;
    final amt = toDoubleSafe(item['waterAmount'] ?? item['amount'] ?? item['value']);
    if (amt <= 0) continue;
    final unit = (item['measurementUnit'] ?? item['unit'] ?? 'ml').toString().toLowerCase();
    final double ml;
    if (unit.contains('oz')) {
      ml = amt * 29.5735;
    } else if (unit.contains('cup')) {
      ml = amt * 236.588;
    } else if (unit == 'l' || unit.contains('liter') || unit.contains('litre')) {
      ml = amt * 1000.0;
    } else {
      ml = amt;
    }
    dailyTotals[dk] = (dailyTotals[dk] ?? 0) + ml;
  }

  for (final entry in dailyTotals.entries) {
    final day = dataset.ensureDay(entry.key);
    if (entry.value > day.waterMl) day.waterMl = entry.value;
  }

  if (dailyTotals.isNotEmpty) {
    dataset.sources.add('Fitbit');
    dataset.filesParsed++;
  }
}
