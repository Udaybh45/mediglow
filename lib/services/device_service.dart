import '../models/medicine_model.dart';
import '../utils/app_constants.dart';
import 'firebase_service.dart';
import 'notification_service.dart';

/// Coordinates reminder acknowledgement/snooze actions across Firebase, ESP32, and local notifications.
class DeviceService {
  DeviceService({
    FirebaseService? firebaseService,
    NotificationService? notificationService,
  }) : _firebaseService = firebaseService ?? FirebaseService(),
       _notificationService =
           notificationService ?? NotificationService.instance;

  final FirebaseService _firebaseService;
  final NotificationService _notificationService;

  Future<void> acknowledgeReminder(MedicineSchedule schedule) async {
    await _firebaseService.logReminderEvent(
      scheduleId: schedule.id,
      medicineName: schedule.medicineName,
      compartment: schedule.compartment,
      reminderType: schedule.reminderType,
      scheduledTime: schedule.formattedTime,
      status: AppConstants.statusCompleted,
    );
    await _firebaseService.sendStopCommand(compartment: schedule.compartment);
  }

  Future<void> snoozeReminder(
    MedicineSchedule schedule, {
    int snoozeMinutes = AppConstants.defaultSnoozeMinutes,
  }) async {
    await _firebaseService.logReminderEvent(
      scheduleId: schedule.id,
      medicineName: schedule.medicineName,
      compartment: schedule.compartment,
      reminderType: schedule.reminderType,
      scheduledTime: schedule.formattedTime,
      status: AppConstants.statusSnoozed,
    );
    await _firebaseService.sendStopCommand(compartment: schedule.compartment);
    await _notificationService.scheduleSnoozeNotification(
      schedule: schedule,
      minutes: snoozeMinutes,
    );
  }

  Future<void> markReminderMissed(MedicineSchedule schedule) async {
    await _firebaseService.logReminderEvent(
      scheduleId: schedule.id,
      medicineName: schedule.medicineName,
      compartment: schedule.compartment,
      reminderType: schedule.reminderType,
      scheduledTime: schedule.formattedTime,
      status: AppConstants.statusMissed,
    );
    await _firebaseService.sendStopCommand(compartment: schedule.compartment);
  }
}
