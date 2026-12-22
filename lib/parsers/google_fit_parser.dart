import 'dart:convert';

import '../models/health_dataset.dart';
import 'parse_utils.dart';

String _pickCol(Map<String, String> row, List<String> candidates) {
  for (final cand in candidates) {
    for (final entry in row.entries) {
      if (entry.key.toLowerCase() == cand && entry.value.isNotEmpty) {
        return entry.value;
      }
    }
  }
  for (final cand in candidates) {
    for (final entry in row.entries) {
      if (entry.key.toLowerCase().contains(cand) && entry.value.isNotEmpty) {
        return entry.value;
      }
    }
  }
  return '';
}

double _parseDurationMinutes(dynamic raw, DateTime? start, DateTime? end) {
  if (raw is String) {
    final secMatch = RegExp(r'^([\d.]+)s$', caseSensitive: false).firstMatch(raw.trim());
    if (secMatch != null) return toDoubleSafe(secMatch.group(1)) / 60.0;

    final isoMatch = RegExp(
      r'PT(?:(\d+)H)?(?:(\d+)M)?(?:([\d.]+)S)?',
      caseSensitive: false,
    ).firstMatch(raw.trim());
    if (isoMatch != null) {
      final h = toDoubleSafe(isoMatch.group(1));
      final m = toDoubleSafe(isoMatch.group(2));
      final s = toDoubleSafe(isoMatch.group(3));
      return h * 60 + m + s / 60.0;
    }
  }
  if (raw is num && raw > 0) {
    return raw > 100000 ? raw / 60000.0 : raw / 60.0;
  }
  if (start != null && end != null) {
    final diff = end.difference(start).inMilliseconds;
    if (diff > 0) return diff / 60000.0;
  }
  return 0;
}

/// Parses Takeout/Fit/Daily activity metrics/Daily activity metrics.csv
void parseGoogleFitDailySummaryCsv(String text, HealthDataset dataset) {
  final rows = parseCsv(text);
  var parsed = 0;

  for (final row in rows) {
    final dateKey = toDateKey(_pickCol(row, ['date']));
    if (dateKey == null) continue;

    final day = dataset.ensureDay(dateKey);
    final steps = toIntSafe(_pickCol(row, ['step count', 'steps']));
    final distanceM = toDoubleSafe(_pickCol(row, ['distance (m)', 'distance']));
    final calories = toDoubleSafe(_pickCol(row, ['calories (kcal)', 'calories']));
    final moveMin = toIntSafe(_pickCol(row, ['move minutes count', 'move minutes']));
    final heartPts = toIntSafe(_pickCol(row, ['heart points']));
    final avgHr = toDoubleSafe(_pickCol(row, ['average heart rate (bpm)', 'average heart rate']));
    final weight = toDoubleSafe(_pickCol(row, ['average weight (kg)', 'weight (kg)']));

    final walkMin = toDoubleSafe(_pickCol(row, ['walking duration (ms)'])) / 60000.0;
    final runMin = toDoubleSafe(_pickCol(row, ['running duration (ms)'])) / 60000.0;
    final bikeMin = toDoubleSafe(_pickCol(row, ['cycling duration (ms)', 'biking duration (ms)'])) / 60000.0;
    final sleepMin = toDoubleSafe(_pickCol(row, ['sleeping duration (ms)', 'sleep duration (ms)'])) / 60000.0;

    if (steps > day.steps) day.steps = steps;
    if (distanceM > day.distanceM) day.distanceM = distanceM;
    if (calories > day.calories) day.calories = calories;

    final activeMin = moveMin > 0 ? moveMin : (walkMin + runMin + bikeMin).round();
    if (activeMin > day.activeMinutes) day.activeMinutes = activeMin;
    if (heartPts > day.heartPoints) day.heartPoints = heartPts;
    if (avgHr > 30 && avgHr < 220) day.avgHr.add(avgHr);
    if (weight > 20 && weight < 300) day.weightKg.add(weight);

    if (sleepMin >= 60 && sleepMin <= 1440 && sleepMin > day.sleepMinutes) {
      day.sleepMinutes = sleepMin.round();
      dataset.sleepSessions.add(SleepRecord(
        date: dateKey,
        durationMin: sleepMin.round(),
      ));
    }
    parsed++;
  }

  if (parsed > 0) {
    dataset.sources.add('Google Fit');
    dataset.filesParsed++;
  }
}

/// Fallback parser for per-day Google Fit CSVs (YYYY-MM-DD.csv) when summary CSV is absent.
void parseGoogleFitPerDayCsv(String text, String fileName, HealthDataset dataset) {
  final match = RegExp(r'(\d{4}-\d{2}-\d{2})').firstMatch(fileName);
  if (match == null) return;
  final dateKey = match.group(1)!;

  final rows = parseCsv(text);
  if (rows.isEmpty) return;

  var steps = 0.0;
  var distanceM = 0.0;
  var calories = 0.0;
  var moveMin = 0.0;
  var heartPts = 0.0;
  final hrs = <double>[];

  for (final row in rows) {
    steps += toDoubleSafe(_pickCol(row, ['step count', 'steps']));
    distanceM += toDoubleSafe(_pickCol(row, ['distance (m)', 'distance']));
    calories += toDoubleSafe(_pickCol(row, ['calories (kcal)', 'calories']));
    moveMin += toDoubleSafe(_pickCol(row, ['move minutes count', 'move minutes']));
    heartPts += toDoubleSafe(_pickCol(row, ['heart points']));
    final hr = toDoubleSafe(_pickCol(row, ['average heart rate (bpm)', 'heart rate']));
    if (hr > 30 && hr < 220) hrs.add(hr);
  }

  final day = dataset.ensureDay(dateKey);
  if (steps.round() > day.steps) day.steps = steps.round();
  if (distanceM > day.distanceM) day.distanceM = distanceM;
  if (calories > day.calories) day.calories = calories;
  if (moveMin.round() > day.activeMinutes) day.activeMinutes = moveMin.round();
  if (heartPts.round() > day.heartPoints) day.heartPoints = heartPts.round();
  if (hrs.isNotEmpty && day.avgHr.isEmpty) {
    day.avgHr.add(hrs.reduce((a, b) => a + b) / hrs.length);
  }

  dataset.sources.add('Google Fit');
  dataset.filesParsed++;
}

/// Parses Takeout/Fit/All Sessions/*.json
void parseGoogleFitSessionJson(String text, HealthDataset dataset) {
  dynamic decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    return;
  }

  final list = decoded is List ? decoded : [decoded];
  var added = 0;

  for (final item in list) {
    if (item is! Map) continue;
    final rawActivity = (item['fitnessActivity'] ?? item['activityType'] ?? item['name'])?.toString();
    final startDt = parseTimestamp(item['startTime'] ?? item['startTimeMillis']);
    final endDt = parseTimestamp(item['endTime'] ?? item['endTimeMillis']);
    final dateKey = toDateKey(startDt ?? item['startTime']);
    if (dateKey == null) continue;

    final durationMin = _parseDurationMinutes(item['duration'], startDt, endDt);
    final rawLower = (rawActivity ?? '').toLowerCase();

    if (rawLower.contains('sleep')) {
      if (durationMin >= 60 && durationMin <= 1440) {
        final day = dataset.ensureDay(dateKey);
        if (durationMin > day.sleepMinutes) day.sleepMinutes = durationMin.round();
        dataset.sleepSessions.add(SleepRecord(
          date: dateKey,
          durationMin: durationMin.round(),
          startHour: startDt != null ? startDt.hour + startDt.minute / 60.0 : null,
        ));
        added++;
      }
      continue;
    }

    final name = normalizeActivityName(rawActivity);
    if (name == null || durationMin < 1) continue;

    var calories = 0.0;
    var distanceM = 0.0;
    double? avgHr;

    final aggregate = item['aggregate'];
    if (aggregate is List) {
      for (final agg in aggregate) {
        if (agg is! Map) continue;
        final metric = (agg['metricName'] ?? '').toString().toLowerCase();
        final val = toDoubleSafe(agg['floatValue'] ?? agg['intValue']);
        if (metric.contains('calories')) {
          calories += val;
        } else if (metric.contains('distance')) {
          distanceM += val;
        } else if (metric.contains('heart_rate.summary') && val > 30 && val < 230) {
          avgHr = val;
        }
      }
    }

    dataset.workouts.add(WorkoutRecord(
      id: 'gfit-session-$dateKey-${startDt?.millisecondsSinceEpoch ?? 0}-$name',
      name: name,
      date: dateKey,
      startTimeMs: startDt?.millisecondsSinceEpoch ?? 0,
      durationMin: durationMin,
      calories: calories,
      distanceM: distanceM,
      avgHr: avgHr,
      source: 'Google Fit',
    ));
    added++;
  }

  if (added > 0) {
    dataset.sources.add('Google Fit');
    dataset.filesParsed++;
  }
}

/// Parses Takeout/Fit/Activities/*.tcx workout XML files.
void parseGoogleFitTcx(String text, HealthDataset dataset) {
  if (!text.contains('<Activity')) return;

  final activityRe = RegExp(
    r'<Activity\b[^>]*Sport="([^"]+)"[^>]*>([\s\S]*?)</Activity>',
    caseSensitive: false,
  );
  final lapRe = RegExp(r'<Lap\b[^>]*>([\s\S]*?)</Lap>', caseSensitive: false);
  final idRe = RegExp(r'<Id>([^<]+)</Id>', caseSensitive: false);
  final lapStartRe = RegExp(r'<Lap\b[^>]*StartTime="([^"]+)"', caseSensitive: false);
  final timeRe = RegExp(r'<TotalTimeSeconds>([^<]+)</TotalTimeSeconds>', caseSensitive: false);
  final distRe = RegExp(r'<DistanceMeters>([^<]+)</DistanceMeters>', caseSensitive: false);
  final calRe = RegExp(r'<Calories>([^<]+)</Calories>', caseSensitive: false);
  final ahrRe = RegExp(r'<AverageHeartRateBpm[^>]*>[\s\S]*?<Value>([^<]+)</Value>', caseSensitive: false);
  final mhrRe = RegExp(r'<MaximumHeartRateBpm[^>]*>[\s\S]*?<Value>([^<]+)</Value>', caseSensitive: false);

  var added = 0;
  for (final match in activityRe.allMatches(text)) {
    final name = normalizeActivityName(match.group(1));
    if (name == null) continue;
    final body = match.group(2) ?? '';

    final startStr = idRe.firstMatch(body)?.group(1) ?? lapStartRe.firstMatch(body)?.group(1);
    final startDt = parseTimestamp(startStr);
    final dateKey = toDateKey(startDt);
    if (dateKey == null) continue;

    var totalSec = 0.0;
    var distanceM = 0.0;
    var calories = 0.0;
    final avgHrs = <double>[];
    double? maxHr;

    for (final lap in lapRe.allMatches(body)) {
      final lb = lap.group(1) ?? '';
      totalSec += toDoubleSafe(timeRe.firstMatch(lb)?.group(1));
      distanceM += toDoubleSafe(distRe.firstMatch(lb)?.group(1));
      calories += toDoubleSafe(calRe.firstMatch(lb)?.group(1));
      final ahr = toDoubleSafe(ahrRe.firstMatch(lb)?.group(1));
      if (ahr > 30 && ahr < 230) avgHrs.add(ahr);
      final mhr = toDoubleSafe(mhrRe.firstMatch(lb)?.group(1));
      if (mhr > 30 && mhr < 240 && (maxHr == null || mhr > maxHr)) maxHr = mhr;
    }

    final durationMin = totalSec / 60.0;
    if (durationMin < 1) continue;

    dataset.workouts.add(WorkoutRecord(
      id: 'gfit-tcx-$dateKey-${startDt?.millisecondsSinceEpoch ?? 0}-$name',
      name: name,
      date: dateKey,
      startTimeMs: startDt?.millisecondsSinceEpoch ?? 0,
      durationMin: durationMin,
      calories: calories,
      distanceM: distanceM,
      avgHr: avgHrs.isNotEmpty ? avgHrs.reduce((a, b) => a + b) / avgHrs.length : null,
      maxHr: maxHr,
      source: 'Google Fit',
    ));
    added++;
  }

  if (added > 0) {
    dataset.sources.add('Google Fit');
    dataset.filesParsed++;
  }
}
