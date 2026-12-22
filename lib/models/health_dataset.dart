class DailyMetric {
  DailyMetric({required this.date});

  final String date; // YYYY-MM-DD
  int steps = 0;
  double distanceM = 0;
  double calories = 0;
  int activeMinutes = 0;
  int heartPoints = 0;
  int sleepMinutes = 0;
  final List<double> restingHr = [];
  final List<double> avgHr = [];
  final List<double> weightKg = [];
}

class WorkoutRecord {
  WorkoutRecord({
    required this.id,
    required this.name,
    required this.date,
    required this.startTimeMs,
    required this.durationMin,
    this.calories = 0,
    this.distanceM = 0,
    this.avgHr,
    this.maxHr,
    required this.source,
  });

  final String id;
  final String name;
  final String date; // YYYY-MM-DD
  final int startTimeMs;
  double durationMin;
  double calories;
  double distanceM;
  double? avgHr;
  double? maxHr;
  final String source;
}

class SleepRecord {
  SleepRecord({
    required this.date,
    required this.durationMin,
    this.efficiency,
    this.deepMin = 0,
    this.remMin = 0,
    this.lightMin = 0,
    this.startHour,
  });

  final String date; // YYYY-MM-DD
  final int durationMin;
  int? efficiency;
  int deepMin;
  int remMin;
  int lightMin;
  final double? startHour;
}

class HealthDataset {
  final Set<String> sources = {};
  int filesParsed = 0;
  final Map<String, DailyMetric> daily = {};
  final List<WorkoutRecord> workouts = [];
  final List<SleepRecord> sleepSessions = [];

  DailyMetric ensureDay(String dateKey) {
    return daily.putIfAbsent(dateKey, () => DailyMetric(date: dateKey));
  }
}

class ParseProgress {
  const ParseProgress({
    required this.stage,
    this.detail = '',
    required this.progress,
  });

  final String stage;
  final String detail;
  final double progress; // 0.0 to 1.0
}
