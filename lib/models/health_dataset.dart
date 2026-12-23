class DailyMetric {
  DailyMetric({required this.date});

  final String date; // YYYY-MM-DD
  int steps = 0;
  double distanceM = 0;
  double calories = 0;
  int activeMinutes = 0;
  int heartPoints = 0;
  int sleepMinutes = 0;
  double restingHrSum = 0;
  int restingHrCount = 0;

  void addRestingHr(double bpm) {
    restingHrSum += bpm;
    restingHrCount++;
  }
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
  });

  final String date; // YYYY-MM-DD
  final int durationMin;
  int? efficiency;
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

  /// Merges a worker Isolate's partial dataset into this dataset.
  void mergeFrom(HealthDataset other) {
    sources.addAll(other.sources);
    filesParsed += other.filesParsed;

    for (final entry in other.daily.entries) {
      final src = entry.value;
      final dst = ensureDay(entry.key);
      // Each file accumulates its full day total before writing to `src`; taking max
      // prevents double-counting between overlapping Fit + Fitbit sources on the same date.
      if (src.steps > dst.steps) dst.steps = src.steps;
      if (src.distanceM > dst.distanceM) dst.distanceM = src.distanceM;
      if (src.calories > dst.calories) dst.calories = src.calories;
      if (src.activeMinutes > dst.activeMinutes) dst.activeMinutes = src.activeMinutes;
      if (src.heartPoints > dst.heartPoints) dst.heartPoints = src.heartPoints;
      if (src.sleepMinutes > dst.sleepMinutes) dst.sleepMinutes = src.sleepMinutes;
      if (src.restingHrCount > 0) {
        dst.restingHrSum += src.restingHrSum;
        dst.restingHrCount += src.restingHrCount;
      }
    }

    if (other.workouts.isNotEmpty) workouts.addAll(other.workouts);
    if (other.sleepSessions.isNotEmpty) sleepSessions.addAll(other.sleepSessions);
  }
}

class ParseProgress {
  const ParseProgress({
    required this.stage,
    this.detail = '',
    required this.progress,
    this.filesDone = 0,
    this.filesTotal = 0,
  });

  final String stage;
  final String detail;
  final double progress; // 0.0 to 1.0
  final int filesDone;
  final int filesTotal;
}
