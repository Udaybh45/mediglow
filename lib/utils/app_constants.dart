/// App-wide constants for MediGlow and ESP32 compartment mapping.
class AppConstants {
  AppConstants._();

  static const String appName = 'MediGlow';
  static const String appTagline = 'Smart Medicine Reminder';
  static const String appVersion = '1.0.0';
  static const String databaseUrl =
      'https://mediglow-e4699-default-rtdb.firebaseio.com';
  static const String defaultDeviceId = 'mediGlow01';
  static const String defaultDeviceName = 'MediGlow Box 01';

  static const int totalCompartments = 4;
  static const int defaultSnoozeMinutes = 10;

  static const String reminderBeforeBreakfast = 'before_breakfast';
  static const String reminderAfterBreakfast = 'after_breakfast';
  static const String reminderNormal = 'normal';

  static const String statusCompleted = 'completed';
  static const String statusMissed = 'missed';
  static const String statusSnoozed = 'snoozed';

  static const List<String> shortDayNames = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  /// Returns the allowed reminder types for the given compartment.
  /// Compartment 1 supports Before Breakfast and After Breakfast.
  /// Compartments 2, 3, and 4 use Normal Reminder.
  static List<String> allowedReminderTypesForCompartment(int compartment) {
    if (compartment == 1) {
      return <String>[reminderBeforeBreakfast, reminderAfterBreakfast];
    }
    return <String>[reminderNormal];
  }

  static String reminderTypeLabel(String type) {
    switch (type) {
      case reminderBeforeBreakfast:
        return 'Before Breakfast';
      case reminderAfterBreakfast:
        return 'After Breakfast';
      case reminderNormal:
      default:
        return 'Normal Reminder';
    }
  }

  static String reminderPatternDescription(String type) {
    switch (type) {
      case reminderBeforeBreakfast:
        return 'Steady LED + Continuous Buzzer';
      case reminderAfterBreakfast:
        return 'Blinking LED + 1s ON / 1s OFF Buzzer';
      case reminderNormal:
      default:
        return 'Blinking LED + Short Beep Pattern';
    }
  }

  static String formatTime(int hour, int minute) {
    final int displayHour = hour % 12 == 0 ? 12 : hour % 12;
    final String minuteStr = minute.toString().padLeft(2, '0');
    final String period = hour >= 12 ? 'PM' : 'AM';
    return '$displayHour:$minuteStr $period';
  }

  static String formatDays(List<int> days) {
    final List<int> sorted = List<int>.from(days)..sort();
    if (sorted.length == 7) return 'Every day';
    if (sorted.isEmpty) return 'No days selected';
    if (sorted.length == 5 &&
        sorted.first == 1 &&
        sorted.last == 5) {
      return 'Weekdays';
    }
    if (sorted.length == 2 && sorted.contains(6) && sorted.contains(7)) {
      return 'Weekends';
    }
    return sorted
        .where((d) => d >= 1 && d <= 7)
        .map((d) => shortDayNames[d - 1])
        .join(', ');
  }
}
