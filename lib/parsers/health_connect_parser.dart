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
Future<void> parseHealthConnectSqliteFile(String dbPath, HealthDataset dataset) async {
  final db = await openReadOnlyDatabase(dbPath);
  try {
    var anyData = false;

    // 1. Steps
    final stepRows = await _querySafe(
      db,
      'SELECT start_time, count FROM steps_record_table WHERE count > 0',
    );
    if (stepRows.isNotEmpty) {
      final dailySteps = <String, int>{};
      for (final r in stepRows) {
        final dk = toDateKey(r['start_time']);
        final c = toIntSafe(r['count']);
        if (dk == null || c <= 0) continue;
        dailySteps[dk] = (dailySteps[dk] ?? 0) + c;
      }
      for (final e in dailySteps.entries) {
        final day = dataset.ensureDay(e.key);
        if (e.value > day.steps) day.steps = e.value;
      }
      anyData = true;
    }

    // 2. Distance (meters)
    final distRows = await _querySafe(
      db,
      'SELECT start_time, distance FROM distance_record_table WHERE distance > 0',
    );
    if (distRows.isNotEmpty) {
      final dailyDist = <String, double>{};
      for (final r in distRows) {
        final dk = toDateKey(r['start_time']);
        final d = toDoubleSafe(r['distance']);
        if (dk == null || d <= 0) continue;
        dailyDist[dk] = (dailyDist[dk] ?? 0) + d;
      }
      for (final e in dailyDist.entries) {
        final day = dataset.ensureDay(e.key);
        if (e.value > day.distanceM) day.distanceM = e.value;
      }
      anyData = true;
    }

    // 3. Calories
    var calRows = await _querySafe(
      db,
      'SELECT start_time, energy FROM total_calories_burned_record_table WHERE energy > 0',
    );
    if (calRows.isEmpty) {
      calRows = await _querySafe(
        db,
        'SELECT start_time, energy FROM active_calories_burned_record_table WHERE energy > 0',
      );
    }
    if (calRows.isNotEmpty) {
      final dailyCals = <String, double>{};
      for (final r in calRows) {
        final dk = toDateKey(r['start_time']);
        var e = toDoubleSafe(r['energy']);
        if (dk == null || e <= 0) continue;
        if (e > 50000) e = e / 1000.0; // calories -> kcal
        dailyCals[dk] = (dailyCals[dk] ?? 0) + e;
      }
      for (final entry in dailyCals.entries) {
        final day = dataset.ensureDay(entry.key);
        final kcal = entry.value > 30000 ? entry.value / 1000.0 : entry.value;
        if (kcal > day.calories) day.calories = kcal;
      }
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

      final startDt = DateTime.fromMillisecondsSinceEpoch(startMs);
      final day = dataset.ensureDay(dk);
      if (durationMin.round() > day.sleepMinutes) {
        day.sleepMinutes = durationMin.round();
      }
      dataset.sleepSessions.add(SleepRecord(
        date: dk,
        durationMin: durationMin.round(),
        startHour: startDt.hour + startDt.minute / 60.0,
      ));
      anyData = true;
    }

    // 6. Resting Heart Rate
    final rhrRows = await _querySafe(
      db,
      'SELECT time, beats_per_minute FROM resting_heart_rate_record_table WHERE beats_per_minute > 30',
    );
    for (final r in rhrRows) {
      final dk = toDateKey(r['time']);
      final bpm = toDoubleSafe(r['beats_per_minute']);
      if (dk == null || bpm < 30 || bpm > 150) continue;
      dataset.ensureDay(dk).restingHr.add(bpm);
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
