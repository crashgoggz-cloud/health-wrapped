import 'dart:math';
import 'dart:ui';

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

/// Zero-dependency integer formatter with thousands separators (replaces `package:intl`).
String formatInt(num n) {
  final rounded = n.round();
  final neg = rounded < 0;
  final digits = (neg ? -rounded : rounded).toString();
  final len = digits.length;
  if (len <= 3) return neg ? '-$digits' : digits;

  final sb = StringBuffer();
  if (neg) sb.write('-');
  var firstGroup = len % 3;
  if (firstGroup == 0) firstGroup = 3;
  sb.write(digits.substring(0, firstGroup));
  for (var i = firstGroup; i < len; i += 3) {
    sb.write(',');
    sb.write(digits.substring(i, i + 3));
  }
  return sb.toString();
}

bool _isFourDigits(String s) {
  if (s.length < 4) return false;
  for (var i = 0; i < 4; i++) {
    final c = s.codeUnitAt(i);
    if (c < 0x30 || c > 0x39) return false;
  }
  return true;
}

int _parseTwoDigits(String s, int offset) =>
    (s.codeUnitAt(offset) - 0x30) * 10 + (s.codeUnitAt(offset + 1) - 0x30);

int _parseFourDigits(String s) =>
    (s.codeUnitAt(0) - 0x30) * 1000 +
    (s.codeUnitAt(1) - 0x30) * 100 +
    (s.codeUnitAt(2) - 0x30) * 10 +
    (s.codeUnitAt(3) - 0x30);

String formatDateNice(String dateKey) {
  if (dateKey.length < 10 || dateKey.codeUnitAt(4) != 0x2D || dateKey.codeUnitAt(7) != 0x2D) {
    return dateKey;
  }
  final y = _parseFourDigits(dateKey);
  final m = _parseTwoDigits(dateKey, 5);
  final d = _parseTwoDigits(dateKey, 8);
  if (m < 1 || m > 12 || d < 1 || d > 31) return dateKey;
  final dow = DateTime.utc(y, m, d).weekday % 7; // Sunday=0
  return '${_fullDays[dow]}, ${_fullMonths[m - 1]} $d';
}

String formatDateShort(String dateKey) {
  if (dateKey.length < 10 || dateKey.codeUnitAt(4) != 0x2D || dateKey.codeUnitAt(7) != 0x2D) {
    return dateKey;
  }
  final m = _parseTwoDigits(dateKey, 5);
  final d = _parseTwoDigits(dateKey, 8);
  if (m < 1 || m > 12 || d < 1 || d > 31) return dateKey;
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
  final int standardPizzasWide;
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
  });

  final String name;
  final String emoji;
  final Color color;
  int count;
  double totalMin;

  double get totalHours => totalMin / 60.0;
}

class LongestWorkoutSummary {
  const LongestWorkoutSummary({
    required this.name,
    required this.emoji,
    required this.shortDate,
    required this.durationMin,
  });

  final String name;
  final String emoji;
  final String shortDate;
  final int durationMin;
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
  const StreakSummary({required this.length});
  final int length;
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
    required this.topExercises,
    required this.longestWorkout,
    required this.monthly,
    required this.peakMonth,
    required this.bestDow,
    required this.peakTimeSlot,
    required this.streak,
    required this.sleep,
    required this.archetype,
  });

  final String year;
  final String labelYear;
  final List<String> sources;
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
  final List<ExerciseRank> topExercises;
  final LongestWorkoutSummary? longestWorkout;
  final List<MonthStat> monthly;
  final MonthStat peakMonth;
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
    if (_isFourDigits(dk)) {
      final y = dk.substring(0, 4);
      counts[y] = (counts[y] ?? 0) + 1;
    }
  }
  for (final w in dataset.workouts) {
    if (_isFourDigits(w.date)) {
      final y = w.date.substring(0, 4);
      counts[y] = (counts[y] ?? 0) + 1;
    }
  }
  final list = counts.entries.map((e) => YearOption(e.key, e.value)).toList()
    ..sort((a, b) => b.year.compareTo(a.year));
  return list;
}

String pickDefaultYear(HealthDataset dataset, [List<YearOption>? precomputedYears]) {
  final years = precomputedYears ?? getAvailableYears(dataset);
  if (years.isEmpty) return 'all';
  for (final y in years) {
    if (y.count >= 14) return y.year;
  }
  return years.first.year;
}

double _round1(double v) => (v * 10.0).round() / 10.0;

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
    diameterKm: diameterKm >= 100 ? diameterKm.roundToDouble() : _round1(diameterKm),
    diameterMiles: diameterMiles >= 100 ? diameterMiles.roundToDouble() : _round1(diameterMiles),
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
  final yearPrefix = selectedYear == 'all' ? null : '$selectedYear-';
  bool matchYear(String dk) => yearPrefix == null || dk.startsWith(yearPrefix);

  // 1. Single pass over workouts: top exercises, longest workout, monthly workouts, time-of-day, workout dates
  final exMap = <String, ExerciseRank>{};
  final monthlyWorkouts = List<int>.filled(12, 0);
  final workoutDates = <String>{};
  WorkoutRecord? longestWorkout;
  var workoutCount = 0;
  var totalWorkoutMin = 0.0;
  var workoutActiveMinFallback = 0;
  var earlyCount = 0;
  var middayCount = 0;
  var eveningCount = 0;
  var nightCount = 0;

  for (final w in dataset.workouts) {
    if (!matchYear(w.date)) continue;
    workoutCount++;
    totalWorkoutMin += w.durationMin;
    workoutActiveMinFallback += w.durationMin.round();
    workoutDates.add(w.date);

    if (longestWorkout == null || w.durationMin > longestWorkout.durationMin) {
      longestWorkout = w;
    }

    final rank = exMap.putIfAbsent(w.name, () {
      final st = getActivityStyle(w.name);
      return ExerciseRank(name: w.name, emoji: st.emoji, color: st.color);
    });
    rank.count++;
    rank.totalMin += w.durationMin;

    if (w.date.length >= 7) {
      final m = _parseTwoDigits(w.date, 5);
      if (m >= 1 && m <= 12) monthlyWorkouts[m - 1]++;
    }

    if (w.startTimeMs > 0) {
      final hr = DateTime.fromMillisecondsSinceEpoch(w.startTimeMs).hour;
      if (hr >= 4 && hr < 11) {
        earlyCount++;
      } else if (hr >= 11 && hr < 16) {
        middayCount++;
      } else if (hr >= 16 && hr < 21) {
        eveningCount++;
      } else {
        nightCount++;
      }
    }
  }

  final topExercises = exMap.values.toList()
    ..sort((a, b) {
      final cmp = b.totalMin.compareTo(a.totalMin);
      return cmp != 0 ? cmp : b.count.compareTo(a.count);
    });

  // 2. Single pass over daily metrics: totals, peak day, RHR, monthly steps, DOW, weekend share & active epoch days
  var daysTracked = 0;
  var totalSteps = 0;
  var daysWithSteps = 0;
  var days10k = 0;
  var totalDistanceM = 0.0;
  var totalCalories = 0.0;
  var totalActiveMinutes = 0;
  var totalHeartPoints = 0;
  var rhrSum = 0.0;
  var rhrCount = 0;
  var weekendSteps = 0;
  DailyMetric? peakDay;

  final monthlySteps = List<int>.filled(12, 0);
  final dowTotals = List<int>.filled(7, 0);
  final dowCounts = List<int>.filled(7, 0);
  final activeEpochDays = <int>[];

  for (final d in dataset.daily.values) {
    if (!matchYear(d.date)) continue;
    daysTracked++;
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
    rhrSum += d.restingHrSum;
    rhrCount += d.restingHrCount;

    if (peakDay == null || d.steps > peakDay.steps) {
      peakDay = d;
    }

    if (d.date.length >= 10 && d.date.codeUnitAt(4) == 0x2D && d.date.codeUnitAt(7) == 0x2D) {
      final y = _parseFourDigits(d.date);
      final m = _parseTwoDigits(d.date, 5);
      final dayNum = _parseTwoDigits(d.date, 8);
      if (m >= 1 && m <= 12) {
        monthlySteps[m - 1] += d.steps;
        final isActive = d.steps >= 5000 || d.activeMinutes >= 20 || workoutDates.contains(d.date);
        if (d.steps > 0 || isActive) {
          final utc = DateTime.utc(y, m, dayNum);
          if (d.steps > 0) {
            final dow = utc.weekday % 7;
            dowTotals[dow] += d.steps;
            dowCounts[dow]++;
            if (dow == 0 || dow == 6) weekendSteps += d.steps;
          }
          if (isActive) {
            activeEpochDays.add(utc.millisecondsSinceEpoch ~/ 86400000);
          }
        }
      }
    }
  }
  if (peakDay != null && peakDay.steps == 0) peakDay = null;
  if (totalActiveMinutes == 0 && workoutCount > 0) {
    totalActiveMinutes = workoutActiveMinFallback;
  }

  // O(N log N) integer-only streak calculation (zero DateTime.parse allocations)
  var bestStreak = 0;
  if (activeEpochDays.isNotEmpty) {
    activeEpochDays.sort();
    bestStreak = 1;
    var cur = 1;
    for (var i = 1; i < activeEpochDays.length; i++) {
      final diff = activeEpochDays[i] - activeEpochDays[i - 1];
      if (diff == 1) {
        cur++;
        if (cur > bestStreak) bestStreak = cur;
      } else if (diff > 1) {
        cur = 1;
      }
    }
  }

  final avgDailySteps = daysWithSteps > 0 ? (totalSteps / daysWithSteps).round() : 0;
  final totalKm = totalDistanceM / 1000.0;
  final totalMiles = totalKm * 0.621371;
  final avgDailyDistanceM = daysWithSteps > 0 ? totalDistanceM / daysWithSteps : 0.0;
  final avgDailyKm = avgDailyDistanceM / 1000.0;
  final avgDailyMiles = avgDailyKm * 0.621371;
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
      km: _round1(pKm),
      miles: _round1(pKm * 0.621371),
      calories: peakDay.calories.round(),
      multiplier: avgDailySteps > 0 ? _round1(peakDay.steps / avgDailySteps) : 1.0,
    );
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

  var bestDowIdx = 0;
  var bestDowAvg = dowCounts[0] > 0 ? (dowTotals[0] / dowCounts[0]).round() : 0;
  for (var i = 1; i < 7; i++) {
    final avg = dowCounts[i] > 0 ? (dowTotals[i] / dowCounts[i]).round() : 0;
    if (avg > bestDowAvg) {
      bestDowAvg = avg;
      bestDowIdx = i;
    }
  }
  final bestDow = DowStat(
    shortLabel: _shortDays[bestDowIdx],
    fullLabel: _fullDays[bestDowIdx],
    avgSteps: bestDowAvg,
  );
  final weekendShare = totalSteps > 0 ? weekendSteps / totalSteps : 0.0;

  var peakTimeSlot = 'Anytime Mover';
  var peakSlotCount = 0;
  if (earlyCount > peakSlotCount) {
    peakSlotCount = earlyCount;
    peakTimeSlot = 'Early Bird';
  }
  if (middayCount > peakSlotCount) {
    peakSlotCount = middayCount;
    peakTimeSlot = 'Midday Mover';
  }
  if (eveningCount > peakSlotCount) {
    peakSlotCount = eveningCount;
    peakTimeSlot = 'Evening Warrior';
  }
  if (nightCount > peakSlotCount) {
    peakSlotCount = nightCount;
    peakTimeSlot = 'Night Owl';
  }

  // 3. Single pass over sleep sessions
  var nights = 0;
  var totalSleepMin = 0;
  var effSum = 0;
  var effCount = 0;
  for (final s in dataset.sleepSessions) {
    if (!matchYear(s.date)) continue;
    nights++;
    totalSleepMin += s.durationMin;
    if (s.efficiency != null) {
      effSum += s.efficiency!;
      effCount++;
    }
  }
  final avgSleepHours = nights > 0 ? _round1(totalSleepMin / nights / 60.0) : null;
  final avgSleepEff = effCount > 0 ? (effSum / effCount).round() : null;
  final avgRhr = rhrCount > 0 ? (rhrSum / rhrCount).round() : null;

  final archetype = _computeArchetype(
    avgDailySteps: avgDailySteps,
    topExercises: topExercises,
    weekendShare: weekendShare,
    peakTimeSlot: peakTimeSlot,
    longestStreak: bestStreak,
    workoutCount: workoutCount,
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
    );
  }

  return WrappedReport(
    year: selectedYear,
    labelYear: selectedYear == 'all' ? 'All-Time' : selectedYear,
    sources: dataset.sources.toList()..sort(),
    daysTracked: daysTracked,
    totalSteps: totalSteps,
    avgDailySteps: avgDailySteps,
    days10k: days10k,
    totalKm: _round1(totalKm),
    totalMiles: _round1(totalMiles),
    avgDailyKm: _round1(avgDailyKm),
    avgDailyMiles: _round1(avgDailyMiles),
    avgDailyHotdogs: avgDailyHotdogs,
    totalYearHotdogs: totalYearHotdogs,
    pizzaOrbit: _buildPizzaOrbit(totalKm),
    distanceComparison: _buildDistanceComparison(totalKm),
    peakStepDay: peakSummary,
    workoutCount: workoutCount,
    totalWorkoutHours: _round1(totalWorkoutMin / 60.0),
    totalActiveMinutes: totalActiveMinutes,
    totalActiveHours: _round1(totalActiveMinutes / 60.0),
    totalCalories: totalCalories.round(),
    pizzaSlices: (totalCalories / 285.0).round(),
    totalHeartPoints: totalHeartPoints,
    avgRestingHr: avgRhr,
    topExercises: topExercises,
    longestWorkout: longestSummary,
    monthly: monthly,
    peakMonth: monthly[peakMonthIdx],
    bestDow: bestDow,
    peakTimeSlot: peakTimeSlot,
    streak: StreakSummary(length: bestStreak),
    sleep: SleepSummary(
      nightsTracked: nights,
      totalHours: (totalSleepMin / 60.0).round(),
      avgHours: avgSleepHours,
      avgEfficiency: avgSleepEff,
    ),
    archetype: archetype,
  );
}
