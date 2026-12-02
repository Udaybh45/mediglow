import '../utils/app_constants.dart';

/// Represents a medicine reminder schedule stored under
/// `/devices/{deviceId}/schedule/{id}` in Firebase Realtime Database.
class MedicineSchedule {
  const MedicineSchedule({
    required this.id,
    required this.medicineName,
    required this.compartment,
    required this.enabled,
    required this.hour,
    required this.minute,
    required this.reminderType,
    required this.durationSeconds,
    required this.days,
  });

  final String id;
  final String medicineName;
  final int compartment; // 1..4
  final bool enabled;
  final int hour; // 0..23
  final int minute; // 0..59
  final String reminderType; // before_breakfast, after_breakfast, normal
  final int durationSeconds;
  final List<int> days; // 1=Mon .. 7=Sun (matches DateTime.weekday)

  String get formattedTime => AppConstants.formatTime(hour, minute);
  String get reminderTypeLabel => AppConstants.reminderTypeLabel(reminderType);
  String get daysSummary => AppConstants.formatDays(days);

  int get minutesFromMidnight => hour * 60 + minute;

  bool occursOnWeekday(int weekday) => days.contains(weekday);

  /// Returns the next upcoming [DateTime] occurrence of this schedule.
  DateTime? nextOccurrenceFrom(DateTime now) {
    if (!enabled || days.isEmpty) return null;
    for (int offset = 0; offset < 8; offset++) {
      final DateTime candidateDay = now.add(Duration(days: offset));
      if (!days.contains(candidateDay.weekday)) continue;
      final DateTime candidate = DateTime(
        candidateDay.year,
        candidateDay.month,
        candidateDay.day,
        hour,
        minute,
      );
      if (candidate.isAfter(now) ||
          (candidate.year == now.year &&
              candidate.month == now.month &&
              candidate.day == now.day &&
              candidate.hour == now.hour &&
              candidate.minute == now.minute)) {
        return candidate;
      }
    }
    return null;
  }

  /// Checks whether two active schedules in the same compartment overlap in day & time.
  bool conflictsWith(MedicineSchedule other) {
    if (id == other.id) return false;
    if (!enabled || !other.enabled) return false;
    if (compartment != other.compartment) return false;

    final bool sharesDay = days.any((day) => other.days.contains(day));
    if (!sharesDay) return false;

    // Treat times within 2 minutes of each other (or overlapping alert window) as conflicting
    final int diffMinutes = (minutesFromMidnight - other.minutesFromMidnight).abs();
    final int windowMinutes = ((durationSeconds > other.durationSeconds
                ? durationSeconds
                : other.durationSeconds) /
            60)
        .ceil()
        .clamp(1, 15);
    return diffMinutes <= windowMinutes;
  }

  MedicineSchedule copyWith({
    String? id,
    String? medicineName,
    int? compartment,
    bool? enabled,
    int? hour,
    int? minute,
    String? reminderType,
    int? durationSeconds,
    List<int>? days,
  }) {
    return MedicineSchedule(
      id: id ?? this.id,
      medicineName: medicineName ?? this.medicineName,
      compartment: compartment ?? this.compartment,
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      reminderType: reminderType ?? this.reminderType,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      days: days ?? this.days,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'medicineName': medicineName,
      'compartment': compartment,
      'enabled': enabled,
      'hour': hour,
      'minute': minute,
      'reminderType': reminderType,
      'durationSeconds': durationSeconds,
      'days': days,
    };
  }

  factory MedicineSchedule.fromMap(String id, Map<dynamic, dynamic> map) {
    final int parsedCompartment =
        _toInt(map['compartment']) ?? _toInt(id) ?? 1;
    final String rawType =
        (map['reminderType'] as String?) ?? AppConstants.reminderNormal;
    final String normalizedType =
        AppConstants.allowedReminderTypesForCompartment(parsedCompartment)
                .contains(rawType)
            ? rawType
            : AppConstants.allowedReminderTypesForCompartment(parsedCompartment)
                .first;

    final List<int> parsedDays = <int>[];
    final dynamic rawDays = map['days'];
    if (rawDays is List) {
      for (final dynamic item in rawDays) {
        final int? day = _toInt(item);
        if (day != null && day >= 1 && day <= 7) {
          parsedDays.add(day);
        }
      }
    }
    if (parsedDays.isEmpty) {
      parsedDays.addAll(const <int>[1, 2, 3, 4, 5, 6, 7]);
    }

    return MedicineSchedule(
      id: id,
      medicineName: (map['medicineName'] as String?) ?? 'Medicine',
      compartment: parsedCompartment.clamp(1, AppConstants.totalCompartments),
      enabled: map['enabled'] is bool ? map['enabled'] as bool : true,
      hour: (_toInt(map['hour']) ?? 8).clamp(0, 23),
      minute: (_toInt(map['minute']) ?? 0).clamp(0, 59),
      reminderType: normalizedType,
      durationSeconds: (_toInt(map['durationSeconds']) ?? 15).clamp(5, 120),
      days: parsedDays,
    );
  }

  static int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
