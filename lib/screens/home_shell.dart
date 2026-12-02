import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/device_model.dart';
import '../models/doctor_model.dart';
import '../models/medicine_model.dart';
import '../models/reminder_model.dart';
import '../services/auth_service.dart';
import '../services/device_service.dart';
import '../services/firebase_service.dart';
import '../services/notification_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';
import 'add_medicine_screen.dart';
import 'dashboard_screen.dart';
import 'doctor_dashboard_screen.dart';
import 'history_screen.dart';
import 'reminder_screen.dart';
import 'schedule_screen.dart';
import 'settings_screen.dart';

/// Main authenticated shell with bottom navigation bar (Home, Schedule, History, Settings)
/// and real-time Firebase + Notification synchronization.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});

  final User user;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final FirebaseService _firebaseService = FirebaseService();
  final DeviceService _deviceService = DeviceService();

  int _selectedIndex = 0;
  StreamSubscription<NotificationActionEvent>? _notifSub;
  StreamSubscription<List<AppointmentRecord>>? _apptSub;
  String _watchedPatientId = '';
  String _lastSyncedDigest = '';

  @override
  void initState() {
    super.initState();
    _initUserAndNotifications();
    _notifSub = NotificationService.instance.actionStream.listen(
      _onNotificationAction,
    );
  }

  Future<void> _initUserAndNotifications() async {
    try {
      final Completer<void>? regLock = AuthService.activeRegistrationLock;
      if (regLock != null && !regLock.isCompleted) {
        await regLock.future;
      }
      await _firebaseService.ensureUserAndDeviceInitialized(
        uid: widget.user.uid,
        email: widget.user.email ?? '',
        name: widget.user.displayName,
      );
    } catch (e) {
      debugPrint('User/device init warning: $e');
    }
    try {
      await NotificationService.instance.requestPermissions();
    } catch (e) {
      debugPrint('Notification permission warning: $e');
    }
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    _apptSub?.cancel();
    super.dispose();
  }

  void _ensureAppointmentWatcher(String patientId) {
    if (_watchedPatientId == patientId) return;
    _watchedPatientId = patientId;
    _apptSub?.cancel();
    _apptSub = _firebaseService
        .watchPatientAppointments(patientId)
        .listen(_checkAppointmentStatusNotifications);
  }

  Future<void> _checkAppointmentStatusNotifications(
    List<AppointmentRecord> appointments,
  ) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    for (final AppointmentRecord appt in appointments) {
      if (appt.status != 'confirmed' && appt.status != 'cancelled') continue;
      final String notifiedKey = 'appt_notified_${appt.id}_${appt.status}';
      if (prefs.getBool(notifiedKey) == true) continue;

      await prefs.setBool(notifiedKey, true);
      await NotificationService.instance.showAppointmentStatusNotification(
        appointment: appt,
      );

      if (mounted) {
        final bool approved = appt.status == 'confirmed';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 5),
            backgroundColor: approved ? AppColors.success : AppColors.error,
            content: Text(
              approved
                  ? 'Appointment approved by ${appt.doctorName} (${appt.timeSlot})!'
                  : '${appt.doctorName} rejected your appointment. Please book on another day.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _onNotificationAction(NotificationActionEvent event) async {
    final Map<String, dynamic> p = event.payload;
    if (p['type'] == 'appointment') {
      if (mounted) {
        setState(() => _selectedIndex = 0);
      }
      return;
    }
    final MedicineSchedule schedule = MedicineSchedule(
      id: (p['scheduleId'] as String?) ?? 'notif_item',
      medicineName: (p['medicineName'] as String?) ?? 'Medicine',
      compartment: (p['compartment'] as num?)?.toInt() ?? 1,
      enabled: true,
      hour: DateTime.now().hour,
      minute: DateTime.now().minute,
      reminderType:
          (p['reminderType'] as String?) ?? AppConstants.reminderNormal,
      durationSeconds: 15,
      days: const <int>[1, 2, 3, 4, 5, 6, 7],
    );

    if (event.actionId == NotificationService.actionAcknowledge) {
      await _deviceService.acknowledgeReminder(schedule);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Acknowledged ${schedule.medicineName}.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
      return;
    }

    if (event.actionId == NotificationService.actionSnooze) {
      await _deviceService.snoozeReminder(schedule);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Snoozed ${schedule.medicineName} for 10 minutes.'),
            backgroundColor: AppColors.warning,
          ),
        );
      }
      return;
    }

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReminderScreen(schedule: schedule),
      ),
    );
  }

  void _syncNotificationsIfNeeded(
    List<MedicineSchedule> schedules,
    bool notificationsEnabled,
  ) {
    final String digest =
        '$notificationsEnabled|${schedules.map((s) => '${s.id}:${s.enabled}:${s.hour}:${s.minute}:${s.days.join(',')}:${s.medicineName}').join(';')}';
    if (digest == _lastSyncedDigest) return;
    _lastSyncedDigest = digest;

    NotificationService.instance
        .syncAllSchedules(
          schedules,
          notificationsEnabled: notificationsEnabled,
        )
        .catchError((Object e) {
          debugPrint('Notification sync warning: $e');
        });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserProfile>(
      stream: _firebaseService.watchUserProfile(widget.user.uid),
      builder: (BuildContext context, AsyncSnapshot<UserProfile> profileSnap) {
        if (profileSnap.hasError) {
          final String err = profileSnap.error.toString();
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card(
                  color: AppColors.cardBackground,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: AppColors.border),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.lock_outline_rounded,
                          color: AppColors.error,
                          size: 42,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Database Permission Error',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          err.contains('permission-denied') ||
                                  err.contains('Permission denied')
                              ? 'Please copy firebase/database.rules.json into Firebase Console -> Realtime Database -> Rules and click Publish.'
                              : err,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.error),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => AuthService().signOut(),
                          child: const Text('Sign Out'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        if (profileSnap.connectionState == ConnectionState.waiting &&
            !profileSnap.hasData) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppColors.primaryTeal),
                  SizedBox(height: 14),
                  Text(
                    'Loading your MediGlow profile...',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final UserProfile profile =
            profileSnap.data ??
            UserProfile(
              uid: widget.user.uid,
              name: widget.user.displayName ?? 'MediGlow User',
              email: widget.user.email ?? '',
              role: 'patient',
              patientId: UserProfile.generatePatientId(widget.user.uid),
              doctorId: UserProfile.generateDoctorId(widget.user.uid),
              deviceId: AppConstants.defaultDeviceId,
              specialization: 'General Physician',
              age: '',
              phone: '',
              bloodGroup: '',
              medicalNotes: '',
              notificationsEnabled: true,
            );

        if (profile.isDoctor) {
          return DoctorShell(profile: profile);
        }

        _ensureAppointmentWatcher(profile.patientId);

        return StreamBuilder<MediGlowDevice>(
          stream: _firebaseService.watchDevice(profile.deviceId),
          builder: (
            BuildContext context,
            AsyncSnapshot<MediGlowDevice> deviceSnap,
          ) {
            final MediGlowDevice device =
                deviceSnap.data ?? MediGlowDevice.empty();

            return StreamBuilder<List<MedicineSchedule>>(
              stream: _firebaseService.watchSchedules(profile.deviceId),
              builder: (
                BuildContext context,
                AsyncSnapshot<List<MedicineSchedule>> scheduleSnap,
              ) {
                final List<MedicineSchedule> schedules =
                    scheduleSnap.data ?? <MedicineSchedule>[];

                _syncNotificationsIfNeeded(
                  schedules,
                  profile.notificationsEnabled,
                );

                return StreamBuilder<List<ReminderLog>>(
                  stream: _firebaseService.watchHistory(profile.deviceId),
                  builder: (
                    BuildContext context,
                    AsyncSnapshot<List<ReminderLog>> historySnap,
                  ) {
                    final List<ReminderLog> history =
                        historySnap.data ?? <ReminderLog>[];

                    final List<Widget> pages = <Widget>[
                      DashboardScreen(
                        profile: profile,
                        device: device,
                        schedules: schedules,
                        history: history,
                        onOpenScheduleTab: () {
                          setState(() => _selectedIndex = 1);
                        },
                      ),
                      ScheduleScreen(schedules: schedules),
                      HistoryScreen(history: history),
                      SettingsScreen(profile: profile, device: device),
                    ];

                    const List<String> titles = <String>[
                      AppConstants.appName,
                      'Medicine Schedule',
                      'Reminder History',
                      'Settings',
                    ];

                    return Scaffold(
                      appBar: AppBar(
                        backgroundColor: AppColors.cardBackground,
                        foregroundColor: AppColors.textPrimary,
                        elevation: 0,
                        title: Row(
                          children: [
                            const Icon(
                              Icons.medication_liquid_rounded,
                              color: AppColors.primaryTeal,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              titles[_selectedIndex],
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      body: IndexedStack(
                        index: _selectedIndex,
                        children: pages,
                      ),
                      floatingActionButton:
                          (_selectedIndex == 0 || _selectedIndex == 1)
                          ? FloatingActionButton.extended(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AddMedicineScreen(
                                      existingSchedules: schedules,
                                    ),
                                  ),
                                );
                              },
                              backgroundColor: AppColors.primaryTeal,
                              foregroundColor: Colors.white,
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Add Medicine'),
                            )
                          : null,
                      bottomNavigationBar: NavigationBar(
                        selectedIndex: _selectedIndex,
                        backgroundColor: AppColors.cardBackground,
                        indicatorColor: AppColors.softCyanSurface,
                        onDestinationSelected: (int index) {
                          setState(() => _selectedIndex = index);
                        },
                        destinations: const [
                          NavigationDestination(
                            icon: Icon(Icons.home_outlined),
                            selectedIcon: Icon(
                              Icons.home_rounded,
                              color: AppColors.primaryTeal,
                            ),
                            label: 'Home',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.calendar_month_outlined),
                            selectedIcon: Icon(
                              Icons.calendar_month_rounded,
                              color: AppColors.primaryTeal,
                            ),
                            label: 'Schedule',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.history_rounded),
                            selectedIcon: Icon(
                              Icons.history_rounded,
                              color: AppColors.primaryTeal,
                            ),
                            label: 'History',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.settings_outlined),
                            selectedIcon: Icon(
                              Icons.settings_rounded,
                              color: AppColors.primaryTeal,
                            ),
                            label: 'Settings',
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
