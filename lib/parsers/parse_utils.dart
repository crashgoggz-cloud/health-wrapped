import 'package:flutter/material.dart';

/// RFC-4180 compliant CSV parser handling quoted fields, escaped quotes, and BOMs.
List<Map<String, String>> parseCsv(String text) {
  if (text.isEmpty) return const [];
  final clean = text.codeUnitAt(0) == 0xFEFF ? text.substring(1) : text;

  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < clean.length; i++) {
    final ch = clean[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < clean.length && clean[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
    } else if (ch == '"') {
      inQuotes = true;
    } else if (ch == ',') {
      row.add(field.toString().trim());
      field.clear();
    } else if (ch == '\r') {
      if (i + 1 >= clean.length || clean[i + 1] != '\n') {
        row.add(field.toString().trim());
        field.clear();
        if (row.any((v) => v.isNotEmpty)) rows.add(row);
        row = <String>[];
      }
    } else if (ch == '\n') {
      row.add(field.toString().trim());
      field.clear();
      if (row.any((v) => v.isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      field.write(ch);
    }
  }

  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString().trim());
    if (row.any((v) => v.isNotEmpty)) rows.add(row);
  }

  if (rows.length < 2) return const [];
  final headers = rows.first.map((h) => h.trim()).toList();
  final result = <Map<String, String>>[];

  for (var r = 1; r < rows.length; r++) {
    final values = rows[r];
    final map = <String, String>{};
    for (var c = 0; c < headers.length; c++) {
      map[headers[c]] = c < values.length ? values[c] : '';
    }
    result.add(map);
  }
  return result;
}

double toDoubleSafe(dynamic value, [double fallback = 0]) {
  if (value == null) return fallback;
  if (value is num) return value.isFinite ? value.toDouble() : fallback;
  final s = value.toString().replaceAll(',', '').trim();
  if (s.isEmpty) return fallback;
  final parsed = double.tryParse(s);
  return (parsed != null && parsed.isFinite) ? parsed : fallback;
}

int toIntSafe(dynamic value, [int fallback = 0]) {
  return toDoubleSafe(value, fallback.toDouble()).round();
}

final RegExp _isoDateRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})');
final RegExp _usDateRe = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2,4})');
final RegExp _usDateTimeRe = RegExp(
  r'^(\d{1,2})/(\d{1,2})/(\d{2,4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?',
);

/// Extracts a YYYY-MM-DD key from ISO strings, Fitbit MM/DD/YY strings, DateTimes, or epoch ints.
String? toDateKey(dynamic input) {
  if (input == null) return null;
  if (input is String) {
    final s = input.trim();
    if (s.isEmpty) return null;
    final iso = _isoDateRe.firstMatch(s);
    if (iso != null) {
      return '${iso.group(1)}-${iso.group(2)}-${iso.group(3)}';
    }
    final us = _usDateRe.firstMatch(s);
    if (us != null) {
      final m = us.group(1)!.padLeft(2, '0');
      final d = us.group(2)!.padLeft(2, '0');
      var y = us.group(3)!;
      if (y.length == 2) {
        final yn = int.tryParse(y) ?? 0;
        y = yn >= 70 ? '19$y' : '20$y';
      }
      return '$y-$m-$d';
    }
  }
  final dt = parseTimestamp(input);
  if (dt == null) return null;
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Parses ISO 8601 strings, Fitbit US timestamps, or epoch timestamps (s / ms / ns).
DateTime? parseTimestamp(dynamic input) {
  if (input == null) return null;
  if (input is DateTime) return input;
  if (input is num) {
    var ms = input.toInt();
    if (ms > 1000000000000000) {
      ms = ms ~/ 1000000; // ns -> ms
    } else if (ms < 100000000000) {
      ms = ms * 1000; // s -> ms
    }
    if (ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }
  final s = input.toString().trim();
  if (s.isEmpty) return null;

  final us = _usDateTimeRe.firstMatch(s);
  if (us != null) {
    var year = int.parse(us.group(3)!);
    if (year < 100) year += year >= 70 ? 1900 : 2000;
    return DateTime(
      year,
      int.parse(us.group(1)!),
      int.parse(us.group(2)!),
      int.tryParse(us.group(4) ?? '0') ?? 0,
      int.tryParse(us.group(5) ?? '0') ?? 0,
      int.tryParse(us.group(6) ?? '0') ?? 0,
    );
  }

  return DateTime.tryParse(s)?.toLocal();
}

const Map<String, String> _activityAliases = {
  'walking': 'Walking',
  'walk': 'Walking',
  'brisk_walking': 'Walking',
  'treadmill_walking': 'Walking',
  'running': 'Running',
  'run': 'Running',
  'jogging': 'Running',
  'treadmill_running': 'Running',
  'treadmill': 'Treadmill',
  'biking': 'Cycling',
  'cycling': 'Cycling',
  'bike': 'Cycling',
  'outdoor_bike': 'Cycling',
  'road_biking': 'Cycling',
  'mountain_biking': 'Mountain Biking',
  'spinning': 'Spinning',
  'stationary_biking': 'Indoor Cycling',
  'indoor_cycling': 'Indoor Cycling',
  'biking_stationary': 'Indoor Cycling',
  'swimming': 'Swimming',
  'swim': 'Swimming',
  'pool_swimming': 'Swimming',
  'open_water_swimming': 'Swimming',
  'hiking': 'Hiking',
  'hike': 'Hiking',
  'weights': 'Strength Training',
  'weightlifting': 'Strength Training',
  'weight_lifting': 'Strength Training',
  'strength_training': 'Strength Training',
  'gym': 'Strength Training',
  'circuit_training': 'Circuit Training',
  'hiit': 'HIIT',
  'high_intensity_interval_training': 'HIIT',
  'interval_workout': 'HIIT',
  'crossfit': 'CrossFit',
  'yoga': 'Yoga',
  'pilates': 'Pilates',
  'stretching': 'Stretching',
  'elliptical': 'Elliptical',
  'rowing': 'Rowing',
  'rowing_machine': 'Rowing',
  'ergometer': 'Rowing',
  'stair_climbing': 'Stair Climber',
  'stair_climbing_machine': 'Stair Climber',
  'stairclimber': 'Stair Climber',
  'tennis': 'Tennis',
  'badminton': 'Badminton',
  'squash': 'Squash',
  'pickleball': 'Pickleball',
  'basketball': 'Basketball',
  'soccer': 'Football / Soccer',
  'football_soccer': 'Football / Soccer',
  'golf': 'Golf',
  'boxing': 'Boxing',
  'kickboxing': 'Kickboxing',
  'martial_arts': 'Martial Arts',
  'dancing': 'Dancing',
  'aerobics': 'Aerobics',
  'workout': 'Workout',
  'sport': 'Sports',
  'calisthenics': 'Calisthenics',
  'core_training': 'Core Training',
  'skiing': 'Skiing',
  'snowboarding': 'Snowboarding',
  'kayaking': 'Kayaking',
  'paddling': 'Paddling',
  'rock_climbing': 'Rock Climbing',
  'climbing': 'Rock Climbing',
  'guided_breathing': 'Mindfulness',
  'meditation': 'Meditation',
  'other': 'Other Workout',
  'unknown': 'Other Workout',
};

const Set<String> _ignoredActivities = {
  'still',
  'in_vehicle',
  'tilting',
  'sleep',
  'sleeping',
  'sleep_light',
  'sleep_deep',
  'sleep_rem',
  'sleep_awake',
  'light_sleep',
  'deep_sleep',
  'rem_sleep',
  'awake',
  'sedentary',
};

String? normalizeActivityName(String? raw) {
  if (raw == null) return null;
  final cleaned = raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');

  if (cleaned.isEmpty || _ignoredActivities.contains(cleaned)) return null;
  final mapped = _activityAliases[cleaned];
  if (mapped != null) return mapped;

  return cleaned
      .split('_')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

class ActivityStyle {
  const ActivityStyle(this.emoji, this.color);
  final String emoji;
  final Color color;
}

ActivityStyle getActivityStyle(String name) {
  final n = name.toLowerCase();
  if (n.contains('run') || n.contains('treadmill')) {
    return const ActivityStyle('🏃', Color(0xFFFF4D6D));
  }
  if (n.contains('walk')) {
    return const ActivityStyle('🚶', Color(0xFF00F5D4));
  }
  if (n.contains('cycl') || n.contains('bik') || n.contains('spin')) {
    return const ActivityStyle('🚴', Color(0xFFFEE440));
  }
  if (n.contains('row')) {
    return const ActivityStyle('🚣', Color(0xFF00BBF9));
  }
  if (n.contains('swim')) {
    return const ActivityStyle('🏊', Color(0xFF38BDF8));
  }
  if (n.contains('hik')) {
    return const ActivityStyle('🥾', Color(0xFF4ADE80));
  }
  if (n.contains('strength') ||
      n.contains('weight') ||
      n.contains('lift') ||
      n.contains('calisthenics')) {
    return const ActivityStyle('🏋️', Color(0xFFF97316));
  }
  if (n.contains('yoga') || n.contains('pilates') || n.contains('stretch')) {
    return const ActivityStyle('🧘', Color(0xFFC084FC));
  }
  if (n.contains('hiit') || n.contains('crossfit') || n.contains('circuit')) {
    return const ActivityStyle('⚡', Color(0xFFF43F5E));
  }
  if (n.contains('box') || n.contains('martial')) {
    return const ActivityStyle('🥊', Color(0xFFEF4444));
  }
  if (n.contains('tennis') ||
      n.contains('pickle') ||
      n.contains('squash') ||
      n.contains('badminton')) {
    return const ActivityStyle('🎾', Color(0xFFA3E635));
  }
  if (n.contains('soccer') || n.contains('football')) {
    return const ActivityStyle('⚽', Color(0xFF22C55E));
  }
  if (n.contains('basket')) {
    return const ActivityStyle('🏀', Color(0xFFFB923C));
  }
  if (n.contains('golf')) {
    return const ActivityStyle('⛳', Color(0xFF34D399));
  }
  if (n.contains('climb')) {
    return const ActivityStyle('🧗', Color(0xFFFBBF24));
  }
  if (n.contains('ski') || n.contains('snow')) {
    return const ActivityStyle('⛷️', Color(0xFF60A5FA));
  }
  if (n.contains('danc')) {
    return const ActivityStyle('💃', Color(0xFFEC4899));
  }
  if (n.contains('elliptical') || n.contains('stair')) {
    return const ActivityStyle('🔥', Color(0xFFFB7185));
  }
  return const ActivityStyle('💪', Color(0xFFA855F7));
}
