import 'package:sqflite/sqflite.dart';

import '../models/health_dataset.dart';
import 'parse_utils.dart';

const Map<int, String> _hcExerciseTypes = {
  0: 'Workout',
  2: 'Badminton',
  4: 'Baseball',
  5: 'Basketball',
  8: 'Cycling',
  9: 'Indoor Cycling',
  10: 'Boot Camp',
  11: 'Boxing',
  13: 'Calisthenics',
  14: 'Cricket',
  16: 'Dancing',
  25: 'Elliptical',
  26: 'Exercise Class',
  27: 'Fencing',
  28: 'Football',
  29: 'Australian Football',
  31: 'Frisbee',
  32: 'Golf',
  33: 'Mindfulness',
  34: 'Gymnastics',
  35: 'Handball',
  36: 'HIIT',
  37: 'Hiking',
  38: 'Ice Hockey',
  39: 'Ice Skating',
  44: 'Martial Arts',
  46: 'Paddling',
  47: 'Paragliding',
  48: 'Pilates',
  50: 'Racquetball',
  51: 'Rock Climbing',
  52: 'Roller Hockey',
  53: 'Rowing',
  54: 'Rowing',
  55: 'Rugby',
  56: 'Running',
  57: 'Treadmill',
  58: 'Sailing',
  59: 'Scuba Diving',
  60: 'Skating',
  61: 'Skiing',
  62: 'Snowboarding',
  63: 'Snowshoeing',
  64: 'Football / Soccer',
  65: 'Softball',
  66: 'Squash',
  68: 'Stair Climber',
  69: 'Stair Climber',
  70: 'Strength Training',
  71: 'Stretching',
  72: 'Surfing',
  73: 'Swimming',
  74: 'Swimming',
  75: 'Table Tennis',
  76: 'Tennis',
  78: 'Volleyball',
  79: 'Walking',
  80: 'Water Polo',
  81: 'Strength Training',
  82: 'Wheelchair',
  83: 'Yoga',
};

Future<List<Map<String, Object?>>> _querySafe(Database db, String sql) async {
  try {
    return await db.rawQuery(sql);
  } catch (_) {
    return const [];
  }
}

/// Parses an Android Health Connect exported SQLite database (`health_connect_export.db`)
/// completely on-device using Android's native SQLite runtime via `sqflite`.
/// Uses native SQL `GROUP BY` daily aggregation for high-volume tables (steps, distance,
/// calories, resting HR) to avoid marshaling 100k+ individual rows across MethodChannel.
Future<void> parseHealthConnectSqliteFile(String dbPath, HealthDataset dataset) async {
  final db = await openReadOnlyDatabase(dbPath);
  try {
    var anyData = false;

    // 1. Steps — aggregated natively in SQLite C engine
    final stepRows = await _querySafe(
      db,
      "SELECT date(start_time / 1000, 'unixepoch', 'localtime') AS d, SUM(count) AS total "
      'FROM steps_record_table WHERE count > 0 AND start_time > 0 GROUP BY d',
    );
    for (final r in stepRows) {
      final dk = r['d']?.toString();
      final total = toIntSafe(r['total']);
      if (dk == null || dk.length != 10 || total <= 0) continue;
      final day = dataset.ensureDay(dk);
      if (total > day.steps) day.steps = total;
      anyData = true;
    }

    // 2. Distance (meters) — aggregated natively in SQLite
    final distRows = await _querySafe(
      db,
      "SELECT date(start_time / 1000, 'unixepoch', 'localtime') AS d, SUM(distance) AS total "
      'FROM distance_record_table WHERE distance > 0 AND start_time > 0 GROUP BY d',
    );
    for (final r in distRows) {
      final dk = r['d']?.toString();
      final total = toDoubleSafe(r['total']);
      if (dk == null || dk.length != 10 || total <= 0) continue;
      final day = dataset.ensureDay(dk);
      if (total > day.distanceM) day.distanceM = total;
      anyData = true;
    }

    // 3. Calories — aggregated natively in SQLite (normalizing per-row cal vs kcal)
    var calRows = await _querySafe(
      db,
      "SELECT date(start_time / 1000, 'unixepoch', 'localtime') AS d, "
      'SUM(CASE WHEN energy > 50000 THEN energy / 1000.0 ELSE energy END) AS total '
      'FROM total_calories_burned_record_table WHERE energy > 0 AND start_time > 0 GROUP BY d',
    );
    if (calRows.isEmpty) {
      calRows = await _querySafe(
        db,
        "SELECT date(start_time / 1000, 'unixepoch', 'localtime') AS d, "
        'SUM(CASE WHEN energy > 50000 THEN energy / 1000.0 ELSE energy END) AS total '
        'FROM active_calories_burned_record_table WHERE energy > 0 AND start_time > 0 GROUP BY d',
      );
    }
    for (final r in calRows) {
      final dk = r['d']?.toString();
      final raw = toDoubleSafe(r['total']);
      if (dk == null || dk.length != 10 || raw <= 0) continue;
      final kcal = raw > 30000 ? raw / 1000.0 : raw;
      final day = dataset.ensureDay(dk);
      if (kcal > day.calories) day.calories = kcal;
      anyData = true;
    }

    // 4. Exercise Sessions
    final exRows = await _querySafe(
      db,
      'SELECT start_time, end_time, exercise_type, title FROM exercise_session_record_table',
    );
    for (final r in exRows) {
      final startMs = toIntSafe(r['start_time']);
      final endMs = toIntSafe(r['end_time']);
      final durationMin = (endMs - startMs) / 60000.0;
      final dk = toDateKey(startMs);
      if (dk == null || durationMin < 1) continue;

      final typeId = toIntSafe(r['exercise_type']);
      final name = _hcExerciseTypes[typeId] ??
          normalizeActivityName(r['title']?.toString()) ??
          'Workout';

      dataset.workouts.add(WorkoutRecord(
        id: 'hc-ex-$startMs-$name',
        name: name,
        date: dk,
        startTimeMs: startMs,
        durationMin: durationMin,
        source: 'Health Connect',
      ));
      dataset.ensureDay(dk).activeMinutes += durationMin.round();
      anyData = true;
    }

    // 5. Sleep Sessions
    final sleepRows = await _querySafe(
      db,
      'SELECT start_time, end_time FROM sleep_session_record_table',
    );
    for (final r in sleepRows) {
      final startMs = toIntSafe(r['start_time']);
      final endMs = toIntSafe(r['end_time']);
      final durationMin = (endMs - startMs) / 60000.0;
      final dk = toDateKey(endMs > 0 ? endMs : startMs);
      if (dk == null || durationMin < 60 || durationMin > 1440) continue;

      final roundedMin = durationMin.round();
      final day = dataset.ensureDay(dk);
      if (roundedMin > day.sleepMinutes) {
        day.sleepMinutes = roundedMin;
      }
      dataset.sleepSessions.add(SleepRecord(
        date: dk,
        durationMin: roundedMin,
      ));
      anyData = true;
    }

    // 6. Resting Heart Rate — aggregated natively in SQLite
    final rhrRows = await _querySafe(
      db,
      "SELECT date(time / 1000, 'unixepoch', 'localtime') AS d, "
      'SUM(beats_per_minute) AS bpm_sum, COUNT(*) AS bpm_cnt '
      'FROM resting_heart_rate_record_table '
      'WHERE beats_per_minute >= 30 AND beats_per_minute <= 150 AND time > 0 GROUP BY d',
    );
    for (final r in rhrRows) {
      final dk = r['d']?.toString();
      final sum = toDoubleSafe(r['bpm_sum']);
      final cnt = toIntSafe(r['bpm_cnt']);
      if (dk == null || dk.length != 10 || cnt <= 0) continue;
      final day = dataset.ensureDay(dk);
      day.restingHrSum += sum;
      day.restingHrCount += cnt;
      anyData = true;
    }

    // 7. Weight — aggregated natively in SQLite (Health Connect stores grams; normalize if already kg)
    final weightRows = await _querySafe(
      db,
      "SELECT date(time / 1000, 'unixepoch', 'localtime') AS d, "
      'AVG(CASE WHEN weight > 1000 THEN weight / 1000.0 ELSE weight END) AS avg_kg '
      'FROM weight_record_table WHERE weight > 0 AND time > 0 GROUP BY d',
    );
    for (final r in weightRows) {
      final dk = r['d']?.toString();
      final kg = toDoubleSafe(r['avg_kg']);
      if (dk == null || dk.length != 10 || kg < 20 || kg > 350) continue;
      dataset.ensureDay(dk).addWeightKg(kg);
      anyData = true;
    }

    // 8. Body Fat %
    final bfRows = await _querySafe(
      db,
      "SELECT date(time / 1000, 'unixepoch', 'localtime') AS d, AVG(percentage) AS avg_bf "
      'FROM body_fat_record_table WHERE percentage > 0 AND time > 0 GROUP BY d',
    );
    for (final r in bfRows) {
      final dk = r['d']?.toString();
      final pct = toDoubleSafe(r['avg_bf']);
      if (dk == null || dk.length != 10 || pct < 2 || pct > 75) continue;
      dataset.ensureDay(dk).addBodyFatPct(pct);
      anyData = true;
    }

    // 9. SpO2 / Blood Oxygen Saturation
    final spo2Rows = await _querySafe(
      db,
      "SELECT date(time / 1000, 'unixepoch', 'localtime') AS d, AVG(percentage) AS avg_spo2 "
      'FROM oxygen_saturation_record_table WHERE percentage > 0 AND time > 0 GROUP BY d',
    );
    for (final r in spo2Rows) {
      final dk = r['d']?.toString();
      var pct = toDoubleSafe(r['avg_spo2']);
      if (pct > 0 && pct <= 1.0) pct *= 100.0;
      if (dk == null || dk.length != 10 || pct < 70 || pct > 100) continue;
      dataset.ensureDay(dk).addSpo2(pct);
      anyData = true;
    }

    // 10. VO2 Max
    final vo2Rows = await _querySafe(
      db,
      "SELECT date(time / 1000, 'unixepoch', 'localtime') AS d, "
      'AVG(vo2_milliliters_per_minute_kilogram) AS avg_vo2 '
      'FROM vo2_max_record_table WHERE vo2_milliliters_per_minute_kilogram > 0 AND time > 0 GROUP BY d',
    );
    for (final r in vo2Rows) {
      final dk = r['d']?.toString();
      final v = toDoubleSafe(r['avg_vo2']);
      if (dk == null || dk.length != 10 || v < 15 || v > 95) continue;
      dataset.ensureDay(dk).addVo2Max(v);
      anyData = true;
    }

    // 11. HRV (RMSSD ms)
    final hrvRows = await _querySafe(
      db,
      "SELECT date(time / 1000, 'unixepoch', 'localtime') AS d, "
      'AVG(heart_rate_variability_millis) AS avg_hrv '
      'FROM heart_rate_variability_rmssd_record_table WHERE heart_rate_variability_millis > 0 AND time > 0 GROUP BY d',
    );
    for (final r in hrvRows) {
      final dk = r['d']?.toString();
      final ms = toDoubleSafe(r['avg_hrv']);
      if (dk == null || dk.length != 10 || ms < 5 || ms > 250) continue;
      dataset.ensureDay(dk).addHrvMs(ms);
      anyData = true;
    }

    // 12. Floors Climbed
    final floorRows = await _querySafe(
      db,
      "SELECT date(start_time / 1000, 'unixepoch', 'localtime') AS d, SUM(floors) AS total "
      'FROM floors_climbed_record_table WHERE floors > 0 AND start_time > 0 GROUP BY d',
    );
    for (final r in floorRows) {
      final dk = r['d']?.toString();
      final f = toIntSafe(r['total']);
      if (dk == null || dk.length != 10 || f <= 0) continue;
      final day = dataset.ensureDay(dk);
      if (f > day.floors) day.floors = f;
      anyData = true;
    }

    // 13. Hydration (volume in liters -> mL)
    final waterRows = await _querySafe(
      db,
      "SELECT date(start_time / 1000, 'unixepoch', 'localtime') AS d, SUM(volume) AS total "
      'FROM hydration_record_table WHERE volume > 0 AND start_time > 0 GROUP BY d',
    );
    for (final r in waterRows) {
      final dk = r['d']?.toString();
      final raw = toDoubleSafe(r['total']);
      if (dk == null || dk.length != 10 || raw <= 0) continue;
      final ml = raw < 20 ? raw * 1000.0 : raw;
      final day = dataset.ensureDay(dk);
      if (ml > day.waterMl) day.waterMl = ml;
      anyData = true;
    }

    if (anyData) {
      dataset.sources.add('Health Connect');
      dataset.filesParsed++;
    }
  } finally {
    await db.close();
  }
}
