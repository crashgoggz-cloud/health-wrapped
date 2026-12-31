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

  // Optional body composition & extended health metrics
  double weightKgSum = 0;
  int weightKgCount = 0;
  double bodyFatSum = 0;
  int bodyFatCount = 0;
  double bmiSum = 0;
  int bmiCount = 0;
  double spo2Sum = 0;
  int spo2Count = 0;
  double vo2MaxSum = 0;
  int vo2MaxCount = 0;
  double hrvSum = 0;
  int hrvCount = 0;
  int floors = 0;
  double waterMl = 0;

  void addRestingHr(double bpm) {
    restingHrSum += bpm;
    restingHrCount++;
  }

  void addWeightKg(double kg) {
    if (kg >= 20 && kg <= 350) {
      weightKgSum += kg;
      weightKgCount++;
    }
  }

  void addBodyFatPct(double pct) {
    if (pct >= 2 && pct <= 75) {
      bodyFatSum += pct;
      bodyFatCount++;
    }
  }

  void addBmi(double val) {
    if (val >= 10 && val <= 80) {
      bmiSum += val;
      bmiCount++;
    }
  }

  void addSpo2(double pct) {
    if (pct >= 70 && pct <= 100) {
      spo2Sum += pct;
      spo2Count++;
    }
  }

  void addVo2Max(double v) {
    if (v >= 15 && v <= 95) {
      vo2MaxSum += v;
      vo2MaxCount++;
    }
  }

  void addHrvMs(double ms) {
    if (ms >= 5 && ms <= 250) {
      hrvSum += ms;
      hrvCount++;
    }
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
  final Map<String, int> sleepScores = {};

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
      if (src.floors > dst.floors) dst.floors = src.floors;
      if (src.waterMl > dst.waterMl) dst.waterMl = src.waterMl;
      if (src.restingHrCount > 0) {
        dst.restingHrSum += src.restingHrSum;
        dst.restingHrCount += src.restingHrCount;
      }
      if (src.weightKgCount > 0) {
        dst.weightKgSum += src.weightKgSum;
        dst.weightKgCount += src.weightKgCount;
      }
      if (src.bodyFatCount > 0) {
        dst.bodyFatSum += src.bodyFatSum;
        dst.bodyFatCount += src.bodyFatCount;
      }
      if (src.bmiCount > 0) {
        dst.bmiSum += src.bmiSum;
        dst.bmiCount += src.bmiCount;
      }
      if (src.spo2Count > 0) {
        dst.spo2Sum += src.spo2Sum;
        dst.spo2Count += src.spo2Count;
      }
      if (src.vo2MaxCount > 0) {
        dst.vo2MaxSum += src.vo2MaxSum;
        dst.vo2MaxCount += src.vo2MaxCount;
      }
      if (src.hrvCount > 0) {
        dst.hrvSum += src.hrvSum;
        dst.hrvCount += src.hrvCount;
      }
    }

    if (other.workouts.isNotEmpty) workouts.addAll(other.workouts);
    if (other.sleepSessions.isNotEmpty) sleepSessions.addAll(other.sleepSessions);
    if (other.sleepScores.isNotEmpty) {
      other.sleepScores.forEach((date, score) {
        final cur = sleepScores[date] ?? 0;
        if (score > cur) sleepScores[date] = score;
      });
    }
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
