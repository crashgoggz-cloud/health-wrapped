import 'dart:math';

import '../models/health_dataset.dart';

class _DemoWorkoutTemplate {
  const _DemoWorkoutTemplate({
    required this.name,
    required this.weight,
    required this.minMin,
    required this.maxMin,
    required this.kcalPerMin,
    required this.kmPerMin,
  });

  final String name;
  final double weight;
  final int minMin;
  final int maxMin;
  final double kcalPerMin;
  final double kmPerMin;
}

/// Generates a deterministic, realistic 2-year demo HealthDataset (2025 & 2026)
/// so users can preview the full Wrapped experience immediately on first launch.
HealthDataset generateDemoDataset() {
  final dataset = HealthDataset()
    ..sources.addAll(['Google Fit', 'Fitbit'])
    ..filesParsed = 18;

  final rand = Random(20261222);

  const catalog = [
    _DemoWorkoutTemplate(name: 'Running', weight: 0.28, minMin: 28, maxMin: 72, kcalPerMin: 11.2, kmPerMin: 0.175),
    _DemoWorkoutTemplate(name: 'Strength Training', weight: 0.24, minMin: 35, maxMin: 68, kcalPerMin: 7.4, kmPerMin: 0),
    _DemoWorkoutTemplate(name: 'Walking', weight: 0.20, minMin: 25, maxMin: 85, kcalPerMin: 4.8, kmPerMin: 0.088),
    _DemoWorkoutTemplate(name: 'Rowing', weight: 0.14, minMin: 20, maxMin: 48, kcalPerMin: 10.1, kmPerMin: 0.21),
    _DemoWorkoutTemplate(name: 'Cycling', weight: 0.09, minMin: 35, maxMin: 95, kcalPerMin: 9.2, kmPerMin: 0.37),
    _DemoWorkoutTemplate(name: 'Hiking', weight: 0.05, minMin: 75, maxMin: 185, kcalPerMin: 6.8, kmPerMin: 0.075),
  ];

  _DemoWorkoutTemplate pickWorkout() {
    var r = rand.nextDouble();
    for (final w in catalog) {
      r -= w.weight;
      if (r <= 0) return w;
    }
    return catalog.first;
  }

  for (final year in const [2025, 2026]) {
    final start = DateTime(year, 1, 1);
    final end = year == 2026 ? DateTime(2026, 12, 21) : DateTime(2025, 12, 31);

    for (var dt = start; !dt.isAfter(end); dt = dt.add(const Duration(days: 1))) {
      final y = dt.year;
      final m = dt.month;
      final d = dt.day;
      final dow = dt.weekday % 7;
      final dateKey = '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';

      final seasonBoost = 1.0 + 0.24 * sin(((m - 3) / 12.0) * pi * 2);
      final weekendBoost = dow == 6 ? 1.28 : (dow == 0 ? 1.12 : 1.0);
      final isRest = rand.nextDouble() < 0.07;

      var steps = isRest
          ? (2800 + rand.nextDouble() * 2400).round()
          : ((7400 + rand.nextDouble() * 5800) * seasonBoost * weekendBoost).round();

      if (dateKey == '2026-07-18') steps = 29482;
      if (dateKey == '2025-08-16') steps = 25114;

      final distanceM = steps * (0.75 + rand.nextDouble() * 0.06);
      final calories = 1780 + steps * 0.044 + rand.nextDouble() * 280;
      final activeMin = (steps / 165.0 + rand.nextDouble() * 22).round();
      final heartPts = (activeMin * (0.55 + rand.nextDouble() * 0.45)).round();
      final rhr = (56 + (rand.nextDouble() - 0.5) * 6 - (year == 2026 ? 2 : 0)).round().toDouble();

      final day = dataset.ensureDay(dateKey)
        ..steps = steps
        ..distanceM = distanceM
        ..calories = calories
        ..activeMinutes = activeMin
        ..heartPoints = heartPts
        ..addRestingHr(rhr);

      // Realistic weekly body composition check-ins (weight, body fat %, BMI)
      final dayOfYear = dt.difference(start).inDays;
      if (dow == 1 || (m == 1 && d <= 3) || (year == 2026 && m == 12 && d == 20)) {
        final baseStart = year == 2026 ? 84.6 : 87.2;
        final trendDrop = (dayOfYear / 365.0) * (year == 2026 ? 5.8 : 2.6);
        final wobble = sin(dayOfYear / 18.0) * 0.45 + (rand.nextDouble() - 0.5) * 0.5;
        final wKg = baseStart - trendDrop + wobble;
        day.addWeightKg(wKg);

        final bfStart = year == 2026 ? 21.8 : 23.4;
        final bfDrop = (dayOfYear / 365.0) * (year == 2026 ? 3.4 : 1.6);
        day.addBodyFatPct(bfStart - bfDrop + (rand.nextDouble() - 0.5) * 0.35);
        day.addBmi(wKg / (1.80 * 1.80));
      }

      // Bonus optional metrics: VO2 Max, HRV, SpO2, Floors, Hydration
      if (d == 1 || d == 15 || (year == 2026 && m == 12 && d == 20)) {
        final vo2Base = year == 2026 ? 45.0 : 42.5;
        day.addVo2Max(vo2Base + (dayOfYear / 365.0) * 4.2 + (rand.nextDouble() - 0.5) * 0.6);
      }
      if (rand.nextDouble() < 0.72) {
        day.addHrvMs(46 + (year == 2026 ? 6 : 0) + (rand.nextDouble() - 0.5) * 14);
        day.addSpo2(96.8 + rand.nextDouble() * 2.4);
      }
      day.floors = isRest ? (2 + rand.nextInt(5)) : (7 + rand.nextInt(16));
      if (rand.nextDouble() < 0.80) {
        day.waterMl = 1800 + rand.nextDouble() * 1100;
      }

      if (rand.nextDouble() < 0.88) {
        final sleepMin = (395 + rand.nextDouble() * 105 + ((dow == 0 || dow == 6) ? 28 : 0)).round();
        day.sleepMinutes = sleepMin;
        dataset.sleepSessions.add(SleepRecord(
          date: dateKey,
          durationMin: sleepMin,
          efficiency: 85 + rand.nextInt(11),
        ));
      }

      if (dateKey == '2026-07-18') {
        dataset.workouts.add(WorkoutRecord(
          id: 'demo-peak-$dateKey',
          name: 'Hiking',
          date: dateKey,
          startTimeMs: DateTime(2026, 7, 18, 7, 30).millisecondsSinceEpoch,
          durationMin: 194,
          calories: 1340,
          distanceM: 18400,
          avgHr: 138,
          maxHr: 169,
          source: 'Google Fit',
        ));
      } else if (!isRest && rand.nextDouble() < 0.56) {
        final tmpl = pickWorkout();
        final dur = tmpl.minMin + rand.nextInt(tmpl.maxMin - tmpl.minMin + 1);
        final startHr = rand.nextDouble() < 0.58 ? 6 + rand.nextInt(3) : 17 + rand.nextInt(3);
        final startMin = rand.nextInt(60);

        dataset.workouts.add(WorkoutRecord(
          id: 'demo-$dateKey-${tmpl.name}',
          name: tmpl.name,
          date: dateKey,
          startTimeMs: DateTime(y, m, d, startHr, startMin).millisecondsSinceEpoch,
          durationMin: dur.toDouble(),
          calories: dur * tmpl.kcalPerMin,
          distanceM: dur * tmpl.kmPerMin * 1000.0,
          avgHr: 126 + rand.nextInt(32).toDouble(),
          maxHr: 162 + rand.nextInt(22).toDouble(),
          source: rand.nextBool() ? 'Google Fit' : 'Fitbit',
        ));
      }
    }
  }

  return dataset;
}
