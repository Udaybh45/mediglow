import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/doctor_model.dart';
import '../models/medicine_model.dart';
import '../utils/app_constants.dart';

/// Top-level callback required by flutter_local_notifications for background actions.
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  debugPrint(
    'Background notification action: ${response.actionId} payload=${response.payload}',
  );
}

class NotificationActionEvent {
  const NotificationActionEvent({
    required this.actionId,
    required this.payload,
  });

  final String? actionId; // 'acknowledge', 'snooze', or null (body tap)
  final Map<String, dynamic> payload;
}

/// Manages local Android medicine reminder notifications independently of ESP32 uptime.
class NotificationService {
  NotificationService._internal();
  static final NotificationService instance = NotificationService._internal();

  static const String channelId = 'mediglow_reminders';
  static const String channelName = 'MediGlow Medicine Reminders';
  static const String channelDescription =
      'Scheduled alerts for your medicine compartments';

  static const String appointmentChannelId = 'mediglow_appointments';
  static const String appointmentChannelName = 'MediGlow Appointments';
  static const String appointmentChannelDescription =
      'Notifications when a doctor approves or rejects an appointment';

  static const String actionAcknowledge = 'acknowledge';
  static const String actionSnooze = 'snooze';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<NotificationActionEvent> _actionController =
      StreamController<NotificationActionEvent>.broadcast();

  bool _initialized = false;

  Stream<NotificationActionEvent> get actionStream => _actionController.stream;

  Future<void> initialize() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    try {
      final TimezoneInfo tzInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
    } catch (e) {
      debugPrint('Timezone fallback to UTC: $e');
      tz.setLocalLocation(tz.UTC);
    }

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
    );

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    // Create high-importance Android notification channel
    final AndroidFlutterLocalNotificationsPlugin? androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ),
    );
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        appointmentChannelId,
        appointmentChannelName,
        description: appointmentChannelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
      ),
    );

    // Handle cold-start notification tap
    final NotificationAppLaunchDetails? launchDetails = await _plugin
        .getNotificationAppLaunchDetails();
    if (launchDetails != null &&
        launchDetails.didNotificationLaunchApp &&
        launchDetails.notificationResponse != null) {
      _handleNotificationResponse(launchDetails.notificationResponse!);
    }

    _initialized = true;
  }

  void _handleNotificationResponse(NotificationResponse response) {
    final String? rawPayload = response.payload;
    if (rawPayload == null || rawPayload.isEmpty) return;

    try {
      final dynamic decoded = jsonDecode(rawPayload);
      if (decoded is Map<String, dynamic>) {
        _actionController.add(
          NotificationActionEvent(
            actionId: response.actionId,
            payload: decoded,
          ),
        );
      }
    } catch (e) {
      debugPrint('Failed to decode notification payload: $e');
    }
  }

  Future<bool> requestPermissions() async {
    await initialize();
    final AndroidFlutterLocalNotificationsPlugin? androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    final bool? notifGranted =
        await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.requestExactAlarmsPermission();
    return notifGranted ?? true;
  }

  Future<bool> canScheduleExactAlarms() async {
    final AndroidFlutterLocalNotificationsPlugin? androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await androidPlugin?.canScheduleExactNotifications() ?? false;
  }

  NotificationDetails _buildReminderNotificationDetails() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        ticker: 'MediGlow Medicine Reminder',
        category: AndroidNotificationCategory.alarm,
        actions: <AndroidNotificationAction>[
          AndroidNotificationAction(
            actionAcknowledge,
            'Acknowledge',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            actionSnooze,
            'Snooze 10m',
            showsUserInterface: true,
          ),
        ],
      ),
    );
  }

  /// Cancels all previous schedules and reschedules every enabled medicine & weekday.
  Future<void> syncAllSchedules(
    List<MedicineSchedule> schedules, {
    required bool notificationsEnabled,
  }) async {
    await initialize();
    await _plugin.cancelAll();

    if (!notificationsEnabled) return;

    final bool exactAllowed = await canScheduleExactAlarms();
    final AndroidScheduleMode scheduleMode = exactAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    for (final MedicineSchedule schedule in schedules) {
      if (!schedule.enabled) continue;
      for (final int weekday in schedule.days) {
        if (weekday < 1 || weekday > 7) continue;

        final int notificationId = _notificationIdFor(schedule.id, weekday);
        final tz.TZDateTime targetDate = _nextWeekdayTime(
          weekday: weekday,
          hour: schedule.hour,
          minute: schedule.minute,
        );

        final String payload = jsonEncode(<String, dynamic>{
          'scheduleId': schedule.id,
          'medicineName': schedule.medicineName,
          'compartment': schedule.compartment,
          'reminderType': schedule.reminderType,
          'scheduledTime': schedule.formattedTime,
        });

        await _plugin.zonedSchedule(
          id: notificationId,
          title:
              '${schedule.medicineName} • Compartment ${schedule.compartment}',
          body:
              '${schedule.reminderTypeLabel} at ${schedule.formattedTime}. Tap to acknowledge or snooze.',
          scheduledDate: targetDate,
          notificationDetails: _buildReminderNotificationDetails(),
          androidScheduleMode: scheduleMode,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: payload,
        );
      }
    }
  }

  /// Schedules a one-off snooze notification [minutes] from now.
  Future<void> scheduleSnoozeNotification({
    required MedicineSchedule schedule,
    int minutes = AppConstants.defaultSnoozeMinutes,
  }) async {
    await initialize();
    final bool exactAllowed = await canScheduleExactAlarms();
    final AndroidScheduleMode scheduleMode = exactAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    final tz.TZDateTime target = tz.TZDateTime.now(
      tz.local,
    ).add(Duration(minutes: minutes));

    final int snoozeId =
        900000 + (schedule.id.hashCode.abs() % 90000);

    final String payload = jsonEncode(<String, dynamic>{
      'scheduleId': schedule.id,
      'medicineName': schedule.medicineName,
      'compartment': schedule.compartment,
      'reminderType': schedule.reminderType,
      'scheduledTime': schedule.formattedTime,
    });

    await _plugin.zonedSchedule(
      id: snoozeId,
      title:
          'Snoozed: ${schedule.medicineName} • Compartment ${schedule.compartment}',
      body: 'Time to take your ${schedule.reminderTypeLabel} dose.',
      scheduledDate: target,
      notificationDetails: _buildReminderNotificationDetails(),
      androidScheduleMode: scheduleMode,
      payload: payload,
    );
  }

  Future<void> showAppointmentStatusNotification({
    required AppointmentRecord appointment,
  }) async {
    await initialize();
    final String dateLabel = DateFormat(
      'EEE, MMM d',
    ).format(appointment.appointmentDate);

    final bool isApproved = appointment.status == 'confirmed';
    final String title = isApproved
        ? 'Appointment Approved'
        : 'Appointment Rejected — Book Another Day';
    final String noteSuffix = appointment.doctorNote.isNotEmpty
        ? ' Note: ${appointment.doctorNote}'
        : '';
    final String body = isApproved
        ? '${appointment.doctorName} approved your appointment on $dateLabel at ${appointment.timeSlot}.$noteSuffix'
        : '${appointment.doctorName} could not accept $dateLabel (${appointment.timeSlot}). Please book on another day.$noteSuffix';

    final int notifId = 800000 + (appointment.id.hashCode.abs() % 90000);
    await _plugin.show(
      id: notifId,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          appointmentChannelId,
          appointmentChannelName,
          channelDescription: appointmentChannelDescription,
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      payload: jsonEncode(<String, dynamic>{
        'type': 'appointment',
        'appointmentId': appointment.id,
        'status': appointment.status,
      }),
    );
  }

  Future<void> showTestNotification() async {
    await initialize();
    await _plugin.show(
      id: 999999,
      title: 'MediGlow Test Reminder',
      body: 'Compartment 1 • Before Breakfast notifications are working!',
      notificationDetails: _buildReminderNotificationDetails(),
      payload: jsonEncode(<String, dynamic>{
        'scheduleId': 'test_notification',
        'medicineName': 'Sample Vitamin',
        'compartment': 1,
        'reminderType': AppConstants.reminderBeforeBreakfast,
        'scheduledTime': AppConstants.formatTime(
          DateTime.now().hour,
          DateTime.now().minute,
        ),
      }),
    );
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  int _notificationIdFor(String scheduleId, int weekday) {
    final int base = scheduleId.hashCode.abs() % 100000;
    return base * 10 + weekday;
  }

  tz.TZDateTime _nextWeekdayTime({
    required int weekday,
    required int hour,
    required int minute,
  }) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
