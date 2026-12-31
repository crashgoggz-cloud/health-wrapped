import 'dart:convert';

import '../models/health_dataset.dart';
import 'parse_utils.dart';

final RegExp _secDurRe = RegExp(r'^([\d.]+)s$', caseSensitive: false);
final RegExp _isoDurRe = RegExp(
  r'PT(?:(\d+)H)?(?:(\d+)M)?(?:([\d.]+)S)?',
  caseSensitive: false,
);
final RegExp _fileDateRe = RegExp(r'(\d{4}-\d{2}-\d{2})');

String? _extractXmlTagValue(String xml, String openTag, String closeTag, int start, int end) {
  final openIdx = xml.indexOf(openTag, start);
  if (openIdx == -1 || openIdx >= end) return null;
  final gtIdx = xml.indexOf('>', openIdx + openTag.length - 1);
  if (gtIdx == -1 || gtIdx >= end) return null;
  final closeIdx = xml.indexOf(closeTag, gtIdx + 1);
  if (closeIdx == -1 || closeIdx > end) return null;
  return xml.substring(gtIdx + 1, closeIdx).trim();
}

String? _extractXmlAttr(String xml, String attrPrefix, int start, int end) {
  final idx = xml.indexOf(attrPrefix, start);
  if (idx == -1 || idx >= end) return null;
  final valStart = idx + attrPrefix.length;
  final valEnd = xml.indexOf('"', valStart);
  if (valEnd == -1 || valEnd > end) return null;
  return xml.substring(valStart, valEnd);
}

double _parseDurationMinutes(dynamic raw, DateTime? start, DateTime? end) {
  if (raw is String) {
    final trimmed = raw.trim();
    final secMatch = _secDurRe.firstMatch(trimmed);
    if (secMatch != null) return toDoubleSafe(secMatch.group(1)) / 60.0;

    final isoMatch = _isoDurRe.firstMatch(trimmed);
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
  if (rows.isEmpty) return;

  final resolver = CsvColumnResolver(rows.first.keys);
  final dateCols = resolver.resolveKeys(const ['date']);
  final stepCols = resolver.resolveKeys(const ['step count', 'steps']);
  final distCols = resolver.resolveKeys(const ['distance (m)', 'distance']);
  final calCols = resolver.resolveKeys(const ['calories (kcal)', 'calories']);
  final moveCols = resolver.resolveKeys(const ['move minutes count', 'move minutes']);
  final hpCols = resolver.resolveKeys(const ['heart points']);
  final weightCols = resolver.resolveKeys(const ['average weight (kg)', 'weight (kg)', 'min weight (kg)', 'max weight (kg)']);
  final walkCols = resolver.resolveKeys(const ['walking duration (ms)']);
  final runCols = resolver.resolveKeys(const ['running duration (ms)']);
  final bikeCols = resolver.resolveKeys(const ['cycling duration (ms)', 'biking duration (ms)']);
  final sleepCols = resolver.resolveKeys(const ['sleeping duration (ms)', 'sleep duration (ms)']);

  var parsed = 0;

  for (final row in rows) {
    final dateKey = toDateKey(CsvColumnResolver.pick(row, dateCols));
    if (dateKey == null) continue;

    final day = dataset.ensureDay(dateKey);
    final steps = toIntSafe(CsvColumnResolver.pick(row, stepCols));
    final distanceM = toDoubleSafe(CsvColumnResolver.pick(row, distCols));
    final calories = toDoubleSafe(CsvColumnResolver.pick(row, calCols));
    final moveMin = toIntSafe(CsvColumnResolver.pick(row, moveCols));
    final heartPts = toIntSafe(CsvColumnResolver.pick(row, hpCols));
    final weightKg = toDoubleSafe(CsvColumnResolver.pick(row, weightCols));

    final walkMin = toDoubleSafe(CsvColumnResolver.pick(row, walkCols)) / 60000.0;
    final runMin = toDoubleSafe(CsvColumnResolver.pick(row, runCols)) / 60000.0;
    final bikeMin = toDoubleSafe(CsvColumnResolver.pick(row, bikeCols)) / 60000.0;
    final sleepMin = toDoubleSafe(CsvColumnResolver.pick(row, sleepCols)) / 60000.0;

    if (steps > day.steps) day.steps = steps;
    if (distanceM > day.distanceM) day.distanceM = distanceM;
    if (calories > day.calories) day.calories = calories;

    final activeMin = moveMin > 0 ? moveMin : (walkMin + runMin + bikeMin).round();
    if (activeMin > day.activeMinutes) day.activeMinutes = activeMin;
    if (heartPts > day.heartPoints) day.heartPoints = heartPts;
    if (weightKg >= 20 && weightKg <= 350) day.addWeightKg(weightKg);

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
  final match = _fileDateRe.firstMatch(fileName);
  if (match == null) return;
  final dateKey = match.group(1)!;

  final rows = parseCsv(text);
  if (rows.isEmpty) return;

  final resolver = CsvColumnResolver(rows.first.keys);
  final stepCols = resolver.resolveKeys(const ['step count', 'steps']);
  final distCols = resolver.resolveKeys(const ['distance (m)', 'distance']);
  final calCols = resolver.resolveKeys(const ['calories (kcal)', 'calories']);
  final moveCols = resolver.resolveKeys(const ['move minutes count', 'move minutes']);
  final hpCols = resolver.resolveKeys(const ['heart points']);
  final weightCols = resolver.resolveKeys(const ['average weight (kg)', 'weight (kg)']);

  var steps = 0.0;
  var distanceM = 0.0;
  var calories = 0.0;
  var moveMin = 0.0;
  var heartPts = 0.0;
  var weightSum = 0.0;
  var weightCnt = 0;

  for (final row in rows) {
    steps += toDoubleSafe(CsvColumnResolver.pick(row, stepCols));
    distanceM += toDoubleSafe(CsvColumnResolver.pick(row, distCols));
    calories += toDoubleSafe(CsvColumnResolver.pick(row, calCols));
    moveMin += toDoubleSafe(CsvColumnResolver.pick(row, moveCols));
    heartPts += toDoubleSafe(CsvColumnResolver.pick(row, hpCols));
    final w = toDoubleSafe(CsvColumnResolver.pick(row, weightCols));
    if (w >= 20 && w <= 350) {
      weightSum += w;
      weightCnt++;
    }
  }

  final day = dataset.ensureDay(dateKey);
  if (steps.round() > day.steps) day.steps = steps.round();
  if (distanceM > day.distanceM) day.distanceM = distanceM;
  if (calories > day.calories) day.calories = calories;
  if (moveMin.round() > day.activeMinutes) day.activeMinutes = moveMin.round();
  if (heartPts.round() > day.heartPoints) day.heartPoints = heartPts.round();
  if (weightCnt > 0) day.addWeightKg(weightSum / weightCnt);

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

    final startMs = startDt?.millisecondsSinceEpoch ?? 0;
    dataset.workouts.add(WorkoutRecord(
      id: 'gfit-session-$dateKey-$startMs-$name',
      name: name,
      date: dateKey,
      startTimeMs: startMs,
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

/// Parses Takeout/Fit/Activities/*.tcx workout XML files in O(N) time without
/// backtracking regexes, skipping huge `<Track>...</Track>` GPS point blocks.
void parseGoogleFitTcx(String text, HealthDataset dataset) {
  var pos = text.indexOf('<Activity');
  if (pos == -1) return;

  var added = 0;
  final len = text.length;

  while (pos != -1 && pos < len) {
    final tagEnd = text.indexOf('>', pos);
    if (tagEnd == -1) break;
    final actClose = text.indexOf('</Activity>', tagEnd);
    final actEnd = actClose == -1 ? len : actClose;

    final sport = _extractXmlAttr(text, 'Sport="', pos, tagEnd);
    final name = normalizeActivityName(sport);

    if (name != null) {
      // Find <Id> or first <Lap StartTime="...">
      var startStr = _extractXmlTagValue(text, '<Id', '</Id>', tagEnd, actEnd);
      var lapPos = text.indexOf('<Lap', tagEnd);
      if (startStr == null && lapPos != -1 && lapPos < actEnd) {
        final lapTagEnd = text.indexOf('>', lapPos);
        if (lapTagEnd != -1 && lapTagEnd < actEnd) {
          startStr = _extractXmlAttr(text, 'StartTime="', lapPos, lapTagEnd);
        }
      }

      final startDt = parseTimestamp(startStr);
      final dateKey = toDateKey(startDt);

      if (dateKey != null) {
        var totalSec = 0.0;
        var distanceM = 0.0;
        var calories = 0.0;
        var avgHrSum = 0.0;
        var avgHrCount = 0;
        double? maxHr;

        while (lapPos != -1 && lapPos < actEnd) {
          final lapTagEnd = text.indexOf('>', lapPos);
          if (lapTagEnd == -1 || lapTagEnd >= actEnd) break;
          final lapClose = text.indexOf('</Lap>', lapTagEnd);
          final lapEnd = (lapClose == -1 || lapClose > actEnd) ? actEnd : lapClose;

          // Summary tags sit BEFORE <Track>; bounding search before <Track> skips 99% of GPS XML!
          final trackIdx = text.indexOf('<Track', lapTagEnd);
          final headerEnd = (trackIdx != -1 && trackIdx < lapEnd) ? trackIdx : lapEnd;

          totalSec += toDoubleSafe(_extractXmlTagValue(text, '<TotalTimeSeconds', '</TotalTimeSeconds>', lapTagEnd, headerEnd));
          distanceM += toDoubleSafe(_extractXmlTagValue(text, '<DistanceMeters', '</DistanceMeters>', lapTagEnd, headerEnd));
          calories += toDoubleSafe(_extractXmlTagValue(text, '<Calories', '</Calories>', lapTagEnd, headerEnd));

          final avgHrBlock = text.indexOf('<AverageHeartRateBpm', lapTagEnd);
          if (avgHrBlock != -1 && avgHrBlock < headerEnd) {
            final avgHrClose = text.indexOf('</AverageHeartRateBpm>', avgHrBlock);
            final blockEnd = (avgHrClose != -1 && avgHrClose < lapEnd) ? avgHrClose : headerEnd;
            final ahr = toDoubleSafe(_extractXmlTagValue(text, '<Value', '</Value>', avgHrBlock, blockEnd));
            if (ahr > 30 && ahr < 230) {
              avgHrSum += ahr;
              avgHrCount++;
            }
          }

          final maxHrBlock = text.indexOf('<MaximumHeartRateBpm', lapTagEnd);
          if (maxHrBlock != -1 && maxHrBlock < headerEnd) {
            final maxHrClose = text.indexOf('</MaximumHeartRateBpm>', maxHrBlock);
            final blockEnd = (maxHrClose != -1 && maxHrClose < lapEnd) ? maxHrClose : headerEnd;
            final mhr = toDoubleSafe(_extractXmlTagValue(text, '<Value', '</Value>', maxHrBlock, blockEnd));
            if (mhr > 30 && mhr < 240 && (maxHr == null || mhr > maxHr)) maxHr = mhr;
          }

          lapPos = text.indexOf('<Lap', lapEnd);
        }

        final durationMin = totalSec / 60.0;
        if (durationMin >= 1) {
          final startMs = startDt?.millisecondsSinceEpoch ?? 0;
          dataset.workouts.add(WorkoutRecord(
            id: 'gfit-tcx-$dateKey-$startMs-$name',
            name: name,
            date: dateKey,
            startTimeMs: startMs,
            durationMin: durationMin,
            calories: calories,
            distanceM: distanceM,
            avgHr: avgHrCount > 0 ? avgHrSum / avgHrCount : null,
            maxHr: maxHr,
            source: 'Google Fit',
          ));
          added++;
        }
      }
    }

    pos = actClose == -1 ? -1 : text.indexOf('<Activity', actClose + 11);
  }

  if (added > 0) {
    dataset.sources.add('Google Fit');
    dataset.filesParsed++;
  }
}
