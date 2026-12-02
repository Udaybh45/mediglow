import '../utils/app_constants.dart';

/// Represents a logged reminder event stored under
/// `/devices/{deviceId}/history/{id}`.
class ReminderLog {
  const ReminderLog({
    required this.id,
    required this.scheduleId,
    required this.medicineName,
    required this.compartment,
    required this.reminderType,
    required this.scheduledTime,
    required this.status,
    required this.timestamp,
  });

  final String id;
  final String scheduleId;
  final String medicineName;
  final int compartment;
  final String reminderType;
  final String scheduledTime;
  final String status; // completed, missed, snoozed
  final int timestamp;

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(timestamp);

  String get reminderTypeLabel => AppConstants.reminderTypeLabel(reminderType);

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'scheduleId': scheduleId,
      'medicineName': medicineName,
      'compartment': compartment,
      'reminderType': reminderType,
      'scheduledTime': scheduledTime,
      'status': status,
      'timestamp': timestamp,
    };
  }

  factory ReminderLog.fromMap(String id, Map<dynamic, dynamic> map) {
    return ReminderLog(
      id: id,
      scheduleId: (map['scheduleId'] as String?) ?? '',
      medicineName: (map['medicineName'] as String?) ?? 'Medicine',
      compartment: (map['compartment'] as num?)?.toInt() ?? 1,
      reminderType:
          (map['reminderType'] as String?) ?? AppConstants.reminderNormal,
      scheduledTime: (map['scheduledTime'] as String?) ?? '--:--',
      status: (map['status'] as String?) ?? AppConstants.statusCompleted,
      timestamp: (map['timestamp'] as num?)?.toInt() ?? 0,
    );
  }
}
