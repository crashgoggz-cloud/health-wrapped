import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/health_dataset.dart';
import '../parsers/parse_utils.dart';

const List<String> _shortMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const List<String> _fullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const List<String> _shortDays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const List<String> _fullDays = [
  'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
];

final NumberFormat _numFmt = NumberFormat('#,##0', 'en_US');

String formatInt(num n) => _numFmt.format(n.round());

String formatDateNice(String dateKey) {
  final parts = dateKey.split('-');
  if (parts.length != 3) return dateKey;
  final y = int.tryParse(parts[0]) ?? 2026;
  final m = int.tryParse(parts[1]) ?? 1;
  final d = int.tryParse(parts[2]) ?? 1;
  final dt = DateTime(y, m, d);
  final dow = dt.weekday % 7; // Sunday=0
  return '${_fullDays[dow]}, ${_fullMonths[m - 1]} $d';
}

String formatDateShort(String dateKey) {
  final parts = dateKey.split('-');
  if (parts.length != 3) return dateKey;
  final m = int.tryParse(parts[1]) ?? 1;
  final d = int.tryParse(parts[2]) ?? 1;
  return '${_shortMonths[m - 1]} $d';
}

class YearOption {
  const YearOption(this.year, this.count);
  final String year;
  final int count;
}

class DistanceComparison {
  const DistanceComparison({required this.headline, required this.sub});
  final String headline;
  final String sub;
}

class PizzaOrbitSummary {
  const PizzaOrbitSummary({
    required this.diameterKm,
    required this.diameterMiles,
    required this.scaleHeadline,
    required this.scaleDetail,
    required this.standardPizzasWide,
  });

  final double diameterKm;
  final double diameterMiles;
  final String scaleHeadline;
  final String scaleDetail;
  final int standardPizzasWide; // How many 30cm (12") pizzas side-by-side match this diameter
}

class PeakDaySummary {
  const PeakDaySummary({
    required this.date,
    required this.niceDate,
    required this.shortDate,
    required this.steps,
    required this.km,
    required this.miles,
    required this.calories,
    required this.multiplier,
  });

  final String date;
  final String niceDate;
  final String shortDate;
  final int steps;
  final double km;
  final double miles;
  final int calories;
  final double multiplier;
}

class ExerciseRank {
  ExerciseRank({
    required this.name,
    required this.emoji,
    required this.color,
    this.count = 0,
    this.totalMin = 0,
    this.totalCalories = 0,
    this.totalDistanceKm = 0,
  });

  final String name;
  final String emoji;
  final Color color;
  int count;
  double totalMin;
  double totalCalories;
  double totalDistanceKm;

  double get totalHours => totalMin / 60.0;
}

class LongestWorkoutSummary {
  const LongestWorkoutSummary({
    required this.name,
    required this.emoji,
    required this.shortDate,
    required this.durationMin,
    required this.calories,
    required this.distanceKm,
  });

  final String name;
  final String emoji;
  final String shortDate;
  final int durationMin;
  final int calories;
  final double distanceKm;
}

class MonthStat {
  const MonthStat({
    required this.shortLabel,
    required this.fullLabel,
    required this.steps,
    required this.workouts,
  });

  final String shortLabel;
  final String fullLabel;
  final int steps;
  final int workouts;
}

class DowStat {
  const DowStat({
    required this.shortLabel,
    required this.fullLabel,
    required this.avgSteps,
  });

  final String shortLabel;
  final String fullLabel;
  final int avgSteps;
}

class StreakSummary {
  const StreakSummary({
    required this.length,
    this.startDate,
    this.endDate,
  });

  final int length;
  final String? startDate;
  final String? endDate;
}

class SleepSummary {
  const SleepSummary({
    required this.nightsTracked,
    required this.totalHours,
    this.avgHours,
    this.avgEfficiency,
  });

  final int nightsTracked;
  final int totalHours;
  final double? avgHours;
  final int? avgEfficiency;
}

class FitnessArchetype {
  const FitnessArchetype({
    required this.title,
    required this.badge,
    required this.tagline,
    required this.traits,
    required this.gradient,
  });

  final String title;
  final String badge;
  final String tagline;
  final List<String> traits;
  final List<Color> gradient;
}

class WrappedReport {
  const WrappedReport({
    required this.year,
    required this.labelYear,
    required this.sources,
    required this.filesParsed,
    required this.daysTracked,
    required this.totalSteps,
    required this.avgDailySteps,
    required this.days10k,
    required this.totalKm,
    required this.totalMiles,
    required this.avgDailyKm,
    required this.avgDailyMiles,
    required this.avgDailyHotdogs,
    required this.totalYearHotdogs,
    required this.pizzaOrbit,
    required this.distanceComparison,
    required this.peakStepDay,
    required this.workoutCount,
    required this.totalWorkoutHours,
    required this.totalActiveMinutes,
    required this.totalActiveHours,
    required this.totalCalories,
    required this.pizzaSlices,
    required this.totalHeartPoints,
    required this.avgRestingHr,
    required this.avgHeartRate,
    required this.topExercises,
    required this.longestWorkout,
    required this.monthly,
    required this.peakMonth,
    required this.dow,
    required this.bestDow,
    required this.peakTimeSlot,
    required this.streak,
    required this.sleep,
    required this.archetype,
  });

  final String year;
  final String labelYear;
  final List<String> sources;
  final int filesParsed;
  final int daysTracked;
  final int totalSteps;
  final int avgDailySteps;
  final int days10k;
  final double totalKm;
  final double totalMiles;
  final double avgDailyKm;
  final double avgDailyMiles;
  final int avgDailyHotdogs;
  final int totalYearHotdogs;
  final PizzaOrbitSummary pizzaOrbit;
  final DistanceComparison distanceComparison;
  final PeakDaySummary? peakStepDay;
  final int workoutCount;
  final double totalWorkoutHours;
  final int totalActiveMinutes;
  final double totalActiveHours;
  final int totalCalories;
  final int pizzaSlices;
  final int totalHeartPoints;
  final int? avgRestingHr;
  final int? avgHeartRate;
  final List<ExerciseRank> topExercises;
  final LongestWorkoutSummary? longestWorkout;
  final List<MonthStat> monthly;
  final MonthStat peakMonth;
  final List<DowStat> dow;
  final DowStat bestDow;
  final String peakTimeSlot;
  final StreakSummary streak;
  final SleepSummary sleep;
  final FitnessArchetype archetype;

  bool get hasVitals =>
      totalCalories > 0 ||
      avgRestingHr != null ||
      totalHeartPoints > 0 ||
      sleep.avgHours != null;
}

List<YearOption> getAvailableYears(HealthDataset dataset) {
  final counts = <String, int>{};
  for (final dk in dataset.daily.keys) {
    if (dk.length >= 4) {
      final y = dk.substring(0, 4);
      if (RegExp(r'^\d{4}$').hasMatch(y)) {
        counts[y] = (counts[y] ?? 0) + 1;
      }
    }
  }
  for (final w in dataset.workouts) {
    if (w.date.length >= 4) {
      final y = w.date.substring(0, 4);
      if (RegExp(r'^\d{4}$').hasMatch(y)) {
        counts[y] = (counts[y] ?? 0) + 1;
      }
    }
  }
  final list = counts.entries.map((e) => YearOption(e.key, e.value)).toList()
    ..sort((a, b) => b.year.compareTo(a.year));
  return list;
}

String pickDefaultYear(HealthDataset dataset) {
  final years = getAvailableYears(dataset);
  if (years.isEmpty) return 'all';
  for (final y in years) {
    if (y.count >= 14) return y.year;
  }
  return years.first.year;
}

PizzaOrbitSummary _buildPizzaOrbit(double totalKm) {
  final diameterKm = totalKm / pi;
  final diameterMiles = diameterKm * 0.621371;
  final standardPizzasWide = (diameterKm * 1000.0 / 0.30).round();

  String headline;
  String detail;

  if (diameterKm >= 12742) {
    final earths = (diameterKm / 12742).toStringAsFixed(1);
    headline = 'Wider than Planet Earth!';
    detail = 'That’s $earths× Earth’s diameter in pure mozzarella.';
  } else if (diameterKm >= 3474) {
    final moons = (diameterKm / 3474).toStringAsFixed(1);
    headline = 'Bigger than the Moon';
    detail = 'Wide enough to eclipse the Moon ($moons× lunar diameter).';
  } else if (diameterKm >= 2200) {
    headline = 'The size of Pluto';
    detail = 'A dwarf-planet-sized pepperoni pie (~2,377 km across).';
  } else if (diameterKm >= 1200) {
    headline = 'Wide enough to cover Texas';
    detail = 'Bigger than the entire state of Texas (~1,240 km wide).';
  } else if (diameterKm >= 750) {
    headline = 'The size of the UK & France';
    detail = 'Wide enough to blanket Britain from Land’s End to John o’ Groats.';
  } else if (diameterKm >= 400) {
    headline = 'As wide as Great Britain';
    detail = 'A crust big enough to stretch from coast to coast across Britain.';
  } else if (diameterKm >= 200) {
    headline = 'The size of Ireland';
    detail = 'Wide enough to cover the Emerald Isle coast-to-coast.';
  } else if (diameterKm >= 80) {
    headline = 'Bigger than Greater London';
    detail = 'Would blanket the entire M25 orbital motorway in melted cheese.';
  } else if (diameterKm >= 25) {
    headline = 'Bigger than London';
    detail = 'A city-sized pie stretching right across the skyline.';
  } else if (diameterKm >= 5) {
    headline = 'Wider than Central Park';
    detail = 'Bigger than Manhattan’s iconic park — crust included.';
  } else {
    final pitches = max(1, (diameterKm * 10).round());
    headline = '$pitches football pitches wide';
    detail = 'Still the biggest pizza any stadium has ever seen.';
  }

  return PizzaOrbitSummary(
    diameterKm: double.parse(diameterKm.toStringAsFixed(diameterKm >= 100 ? 0 : 1)),
    diameterMiles: double.parse(diameterMiles.toStringAsFixed(diameterMiles >= 100 ? 0 : 1)),
    scaleHeadline: headline,
    scaleDetail: detail,
    standardPizzasWide: standardPizzasWide,
  );
}

DistanceComparison _buildDistanceComparison(double totalKm) {
  final marathons = totalKm / 42.195;
  if (totalKm >= 4000) {
    final crossUs = (totalKm / 4500).toStringAsFixed(1);
    return DistanceComparison(
      headline: '$crossUs× across the United States',
      sub: 'Equal to ${marathons.round()} full marathons on foot.',
    );
  }
  if (totalKm >= 2000) {
    final londonRome = (totalKm / 1435).toStringAsFixed(1);
    return DistanceComparison(
      headline: '${marathons.round()} full marathons',
      sub: 'That’s $londonRome× the distance from London to Rome.',
    );
  }
  if (totalKm >= 800) {
    final londonEdin = (totalKm / 535).toStringAsFixed(1);
    return DistanceComparison(
      headline: '${marathons.round()} full marathons',
      sub: 'Like trekking from London to Edinburgh $londonEdin×.',
    );
  }
  if (totalKm >= 200) {
    final channel = (totalKm / 33.8).round();
    return DistanceComparison(
      headline: '${marathons.toStringAsFixed(1)} marathons covered',
      sub: 'That’s crossing the English Channel $channel times.',
    );
  }
  if (totalKm >= 42) {
    return DistanceComparison(
      headline: '${marathons.toStringAsFixed(1)} marathons of distance',
      sub: 'Every kilometer stacked up.',
    );
  }
  return DistanceComparison(
    headline: '${(totalKm * 10).round()} football pitches',
    sub: 'A strong foundation in motion.',
  );
}

StreakSummary _computeLongestStreak(
  List<DailyMetric> days,
  Set<String> workoutDates, {
  int stepThreshold = 5000,
}) {
  final activeDates = <String>{};
  for (final d in days) {
    if (d.steps >= stepThreshold || d.activeMinutes >= 20 || workoutDates.contains(d.date)) {
      activeDates.add(d.date);
    }
  }
  final sorted = activeDates.toList()..sort();
  if (sorted.isEmpty) return const StreakSummary(length: 0);

  var bestLen = 1;
  var bestStart = sorted.first;
  var bestEnd = sorted.first;
  var curLen = 1;
  var curStart = sorted.first;

  for (var i = 1; i < sorted.length; i++) {
    final prev = DateTime.parse('${sorted[i - 1]}T00:00:00Z');
    final curr = DateTime.parse('${sorted[i]}T00:00:00Z');
    if (curr.difference(prev).inDays == 1) {
      curLen++;
      if (curLen > bestLen) {
        bestLen = curLen;
        bestStart = curStart;
        bestEnd = sorted[i];
      }
    } else {
      curLen = 1;
      curStart = sorted[i];
    }
  }
  return StreakSummary(length: bestLen, startDate: bestStart, endDate: bestEnd);
}

FitnessArchetype _computeArchetype({
  required int avgDailySteps,
  required List<ExerciseRank> topExercises,
  required double weekendShare,
  required String peakTimeSlot,
  required int longestStreak,
  required int workoutCount,
  required double? avgSleepHours,
  required int days10k,
}) {
  final topName = topExercises.isNotEmpty ? topExercises.first.name.toLowerCase() : '';

  if (peakTimeSlot == 'Early Bird' && (workoutCount >= 40 || avgDailySteps >= 8500)) {
    return const FitnessArchetype(
      title: 'The Dawn Strider',
      badge: 'EARLY RISER',
      tagline: 'You won the day before everyone else hit snooze.',
      traits: ['Morning Momentum', 'High Discipline', 'Sunrise Fuel'],
      gradient: [Color(0xFFFF6B6B), Color(0xFFFFD93D), Color(0xFFFF8E53)],
    );
  }
  if (topName.contains('strength') ||
      topName.contains('weight') ||
      topName.contains('hiit') ||
      topName.contains('crossfit')) {
    return const FitnessArchetype(
      title: 'The Iron Ritualist',
      badge: 'POWERHOUSE',
      tagline: 'Heavy sessions, sharp focus, and zero wasted reps.',
      traits: ['Strength First', 'High Intensity', 'Built Different'],
      gradient: [Color(0xFFF97316), Color(0xFFEF4444), Color(0xFF9333EA)],
    );
  }
  if (topName.contains('run') || topName.contains('treadmill')) {
    return const FitnessArchetype(
      title: 'The Asphalt Chaser',
      badge: 'ENDURANCE',
      tagline: 'Laced up, locked in, and always chasing the next split.',
      traits: ['Paced & Focused', 'Cardio Engine', 'Runner’s High'],
      gradient: [Color(0xFFFF007A), Color(0xFF7928CA), Color(0xFF00D2FF)],
    );
  }
  if (topName.contains('cycl') || topName.contains('spin') || topName.contains('row')) {
    return const FitnessArchetype(
      title: 'The Cadence Machine',
      badge: 'PURE WATTS',
      tagline: 'Smooth rhythm, relentless output, and endless endurance.',
      traits: ['High Output', 'Rhythm Driven', 'Stamina Built'],
      gradient: [Color(0xFF00BBF9), Color(0xFF00F5D4), Color(0xFFFEE440)],
    );
  }
  if (weekendShare >= 0.36) {
    return const FitnessArchetype(
      title: 'The Weekend Explorer',
      badge: 'ADVENTURER',
      tagline: 'When Saturday hits, your step counter goes into orbit.',
      traits: ['Big Weekends', 'Trail Energy', 'All-In Days'],
      gradient: [Color(0xFF10B981), Color(0xFF06B6D4), Color(0xFF3B82F6)],
    );
  }
  if (longestStreak >= 25 || days10k >= 120) {
    return FitnessArchetype(
      title: 'The Relentless Pacer',
      badge: 'UNSTOPPABLE',
      tagline: 'Rain, shine, or busy weeks — your streak refused to blink.',
      traits: ['$longestStreak-Day Streak', 'Daily Ritual', 'Consistency Pro'],
      gradient: const [Color(0xFFA855F7), Color(0xFFEC4899), Color(0xFFF59E0B)],
    );
  }
  if (avgSleepHours != null && avgSleepHours >= 7.5 && topName.contains('yoga')) {
    return const FitnessArchetype(
      title: 'The Balanced Alchemist',
      badge: 'RESTORED',
      tagline: 'You mastered the art of moving hard and recovering deeper.',
      traits: ['Mindful Motion', 'Recovery Pro', 'Zen Energy'],
      gradient: [Color(0xFF8B5CF6), Color(0xFF38BDF8), Color(0xFF34D399)],
    );
  }
  if (topExercises.length >= 4 && workoutCount >= 30) {
    return const FitnessArchetype(
      title: 'The Hybrid Athlete',
      badge: 'VERSATILE',
      tagline: 'Why pick one lane when you can dominate every workout?',
      traits: ['Multi-Sport', 'Adaptable', 'Always Moving'],
      gradient: [Color(0xFF06B6D4), Color(0xFF8B5CF6), Color(0xFFF43F5E)],
    );
  }
  return const FitnessArchetype(
    title: 'The Everyday Mover',
    badge: 'IN MOTION',
    tagline: 'Steady steps, real momentum, and miles that quietly add up.',
    traits: ['Steady Cadence', 'Daily Steps', 'Forward Motion'],
    gradient: [Color(0xFF22C55E), Color(0xFF0EA5E9), Color(0xFF6366F1)],
  );
}

WrappedReport buildWrappedReport(HealthDataset dataset, {String selectedYear = 'all'}) {
  bool matchYear(String dk) => selectedYear == 'all' || dk.startsWith('$selectedYear-');

  final days = dataset.daily.values.where((d) => matchYear(d.date)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  final workouts = dataset.workouts.where((w) => matchYear(w.date)).toList();
  final sleepSessions = dataset.sleepSessions.where((s) => matchYear(s.date)).toList();

  var totalSteps = 0;
  var daysWithSteps = 0;
  var days10k = 0;
  var totalDistanceM = 0.0;
  var totalCalories = 0.0;
  var totalActiveMinutes = 0;
  var totalHeartPoints = 0;
  DailyMetric? peakDay;

  final allRhr = <double>[];
  final allAvgHr = <double>[];

  for (final d in days) {
    totalSteps += d.steps;
    if (d.steps > 0) daysWithSteps++;
    if (d.steps >= 10000) days10k++;
    if (d.distanceM > 0) {
      totalDistanceM += d.distanceM;
    } else if (d.steps > 0) {
      totalDistanceM += d.steps * 0.762;
    }
    totalCalories += d.calories;
    totalActiveMinutes += d.activeMinutes;
    totalHeartPoints += d.heartPoints;
    allRhr.addAll(d.restingHr);
    allAvgHr.addAll(d.avgHr);
    if (peakDay == null || d.steps > peakDay.steps) {
      peakDay = d;
    }
  }
  if (peakDay != null && peakDay.steps == 0) peakDay = null;

  if (totalActiveMinutes == 0 && workouts.isNotEmpty) {
    totalActiveMinutes = workouts.fold(0, (s, w) => s + w.durationMin.round());
  }

  final avgDailySteps = daysWithSteps > 0 ? (totalSteps / daysWithSteps).round() : 0;
  final totalKm = totalDistanceM / 1000.0;
  final totalMiles = totalKm * 0.621371;
  final avgDailyDistanceM = daysWithSteps > 0 ? totalDistanceM / daysWithSteps : 0.0;
  final avgDailyKm = avgDailyDistanceM / 1000.0;
  final avgDailyMiles = avgDailyKm * 0.621371;
  // Standard 6-inch (15.24 cm) hotdog laid end-to-end (~5 hotdogs per average 30-inch step)
  const hotdogLengthM = 0.1524;
  final avgDailyHotdogs = (avgDailyDistanceM / hotdogLengthM).round();
  final totalYearHotdogs = (totalDistanceM / hotdogLengthM).round();

  PeakDaySummary? peakSummary;
  if (peakDay != null) {
    final pKm = (peakDay.distanceM > 0 ? peakDay.distanceM : peakDay.steps * 0.762) / 1000.0;
    peakSummary = PeakDaySummary(
      date: peakDay.date,
      niceDate: formatDateNice(peakDay.date),
      shortDate: formatDateShort(peakDay.date),
      steps: peakDay.steps,
      km: double.parse(pKm.toStringAsFixed(1)),
      miles: double.parse((pKm * 0.621371).toStringAsFixed(1)),
      calories: peakDay.calories.round(),
      multiplier: avgDailySteps > 0
          ? double.parse((peakDay.steps / avgDailySteps).toStringAsFixed(1))
          : 1.0,
    );
  }

  // Top exercises
  final exMap = <String, ExerciseRank>{};
  WorkoutRecord? longestWorkout;
  var totalWorkoutMin = 0.0;

  for (final w in workouts) {
    totalWorkoutMin += w.durationMin;
    if (longestWorkout == null || w.durationMin > longestWorkout.durationMin) {
      longestWorkout = w;
    }
    final rank = exMap.putIfAbsent(w.name, () {
      final st = getActivityStyle(w.name);
      return ExerciseRank(name: w.name, emoji: st.emoji, color: st.color);
    });
    rank.count++;
    rank.totalMin += w.durationMin;
    rank.totalCalories += w.calories;
    rank.totalDistanceKm += w.distanceM / 1000.0;
  }

  final topExercises = exMap.values.toList()
    ..sort((a, b) {
      final cmp = b.totalMin.compareTo(a.totalMin);
      return cmp != 0 ? cmp : b.count.compareTo(a.count);
    });

  // Monthly momentum
  final monthlySteps = List<int>.filled(12, 0);
  final monthlyWorkouts = List<int>.filled(12, 0);
  for (final d in days) {
    final m = int.tryParse(d.date.substring(5, 7));
    if (m != null && m >= 1 && m <= 12) monthlySteps[m - 1] += d.steps;
  }
  for (final w in workouts) {
    final m = int.tryParse(w.date.substring(5, 7));
    if (m != null && m >= 1 && m <= 12) monthlyWorkouts[m - 1]++;
  }
  final monthly = List<MonthStat>.generate(
    12,
    (i) => MonthStat(
      shortLabel: _shortMonths[i],
      fullLabel: _fullMonths[i],
      steps: monthlySteps[i],
      workouts: monthlyWorkouts[i],
    ),
  );
  var peakMonthIdx = 0;
  for (var i = 1; i < 12; i++) {
    if (monthlySteps[i] > monthlySteps[peakMonthIdx]) peakMonthIdx = i;
  }
  if (monthlySteps[peakMonthIdx] == 0) {
    for (var i = 1; i < 12; i++) {
      if (monthlyWorkouts[i] > monthlyWorkouts[peakMonthIdx]) peakMonthIdx = i;
    }
  }

  // Day-of-week distribution
  final dowTotals = List<int>.filled(7, 0);
  final dowCounts = List<int>.filled(7, 0);
  var weekendSteps = 0;
  for (final d in days) {
    if (d.steps <= 0) continue;
    final parts = d.date.split('-');
    if (parts.length != 3) continue;
    final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
    final dow = dt.weekday % 7;
    dowTotals[dow] += d.steps;
    dowCounts[dow]++;
    if (dow == 0 || dow == 6) weekendSteps += d.steps;
  }
  final dowList = List<DowStat>.generate(
    7,
    (i) => DowStat(
      shortLabel: _shortDays[i],
      fullLabel: _fullDays[i],
      avgSteps: dowCounts[i] > 0 ? (dowTotals[i] / dowCounts[i]).round() : 0,
    ),
  );
  var bestDowIdx = 0;
  for (var i = 1; i < 7; i++) {
    if (dowList[i].avgSteps > dowList[bestDowIdx].avgSteps) bestDowIdx = i;
  }
  final weekendShare = totalSteps > 0 ? weekendSteps / totalSteps : 0.0;

  // Time-of-day pattern
  final buckets = <String, int>{
    'Early Bird': 0,
    'Midday Mover': 0,
    'Evening Warrior': 0,
    'Night Owl': 0,
  };
  for (final w in workouts) {
    if (w.startTimeMs <= 0) continue;
    final hr = DateTime.fromMillisecondsSinceEpoch(w.startTimeMs).hour;
    if (hr >= 4 && hr < 11) {
      buckets['Early Bird'] = buckets['Early Bird']! + 1;
    } else if (hr >= 11 && hr < 16) {
      buckets['Midday Mover'] = buckets['Midday Mover']! + 1;
    } else if (hr >= 16 && hr < 21) {
      buckets['Evening Warrior'] = buckets['Evening Warrior']! + 1;
    } else {
      buckets['Night Owl'] = buckets['Night Owl']! + 1;
    }
  }
  var peakTimeSlot = 'Anytime Mover';
  var peakSlotCount = 0;
  for (final e in buckets.entries) {
    if (e.value > peakSlotCount) {
      peakSlotCount = e.value;
      peakTimeSlot = e.key;
    }
  }

  // Streak
  final workoutDates = workouts.map((w) => w.date).toSet();
  final streak = _computeLongestStreak(days, workoutDates);

  // Sleep
  final nights = sleepSessions.length;
  final totalSleepMin = sleepSessions.fold<int>(0, (s, x) => s + x.durationMin);
  final avgSleepHours =
      nights > 0 ? double.parse((totalSleepMin / nights / 60.0).toStringAsFixed(1)) : null;
  final effs = sleepSessions.where((s) => s.efficiency != null).map((s) => s.efficiency!).toList();
  final avgSleepEff =
      effs.isNotEmpty ? (effs.reduce((a, b) => a + b) / effs.length).round() : null;

  final avgRhr = allRhr.isNotEmpty ? (allRhr.reduce((a, b) => a + b) / allRhr.length).round() : null;
  final avgHr =
      allAvgHr.isNotEmpty ? (allAvgHr.reduce((a, b) => a + b) / allAvgHr.length).round() : null;

  final archetype = _computeArchetype(
    avgDailySteps: avgDailySteps,
    topExercises: topExercises,
    weekendShare: weekendShare,
    peakTimeSlot: peakTimeSlot,
    longestStreak: streak.length,
    workoutCount: workouts.length,
    avgSleepHours: avgSleepHours,
    days10k: days10k,
  );

  LongestWorkoutSummary? longestSummary;
  if (longestWorkout != null) {
    longestSummary = LongestWorkoutSummary(
      name: longestWorkout.name,
      emoji: getActivityStyle(longestWorkout.name).emoji,
      shortDate: formatDateShort(longestWorkout.date),
      durationMin: longestWorkout.durationMin.round(),
      calories: longestWorkout.calories.round(),
      distanceKm: double.parse((longestWorkout.distanceM / 1000.0).toStringAsFixed(1)),
    );
  }

  return WrappedReport(
    year: selectedYear,
    labelYear: selectedYear == 'all' ? 'All-Time' : selectedYear,
    sources: dataset.sources.toList()..sort(),
    filesParsed: dataset.filesParsed,
    daysTracked: days.length,
    totalSteps: totalSteps,
    avgDailySteps: avgDailySteps,
    days10k: days10k,
    totalKm: double.parse(totalKm.toStringAsFixed(1)),
    totalMiles: double.parse(totalMiles.toStringAsFixed(1)),
    avgDailyKm: double.parse(avgDailyKm.toStringAsFixed(1)),
    avgDailyMiles: double.parse(avgDailyMiles.toStringAsFixed(1)),
    avgDailyHotdogs: avgDailyHotdogs,
    totalYearHotdogs: totalYearHotdogs,
    pizzaOrbit: _buildPizzaOrbit(totalKm),
    distanceComparison: _buildDistanceComparison(totalKm),
    peakStepDay: peakSummary,
    workoutCount: workouts.length,
    totalWorkoutHours: double.parse((totalWorkoutMin / 60.0).toStringAsFixed(1)),
    totalActiveMinutes: totalActiveMinutes,
    totalActiveHours: double.parse((totalActiveMinutes / 60.0).toStringAsFixed(1)),
    totalCalories: totalCalories.round(),
    pizzaSlices: (totalCalories / 285.0).round(),
    totalHeartPoints: totalHeartPoints,
    avgRestingHr: avgRhr,
    avgHeartRate: avgHr,
    topExercises: topExercises,
    longestWorkout: longestSummary,
    monthly: monthly,
    peakMonth: monthly[peakMonthIdx],
    dow: dowList,
    bestDow: dowList[bestDowIdx],
    peakTimeSlot: peakTimeSlot,
    streak: streak,
    sleep: SleepSummary(
      nightsTracked: nights,
      totalHours: (totalSleepMin / 60.0).round(),
      avgHours: avgSleepHours,
      avgEfficiency: avgSleepEff,
    ),
    archetype: archetype,
  );
}
