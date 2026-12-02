import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/device_model.dart';
import '../models/doctor_model.dart';
import '../models/medicine_model.dart';
import '../models/reminder_model.dart';
import '../services/firebase_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';
import '../widgets/compartment_card.dart';
import '../widgets/status_card.dart';
import 'add_medicine_screen.dart';
import 'book_appointment_screen.dart';
import 'reminder_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.profile,
    required this.device,
    required this.schedules,
    required this.history,
    required this.onOpenScheduleTab,
  });

  final UserProfile profile;
  final MediGlowDevice device;
  final List<MedicineSchedule> schedules;
  final List<ReminderLog> history;
  final VoidCallback onOpenScheduleTab;

  Future<void> _showEditHealthInfoDialog(BuildContext context) async {
    final TextEditingController ageCtrl = TextEditingController(
      text: profile.age,
    );
    final TextEditingController phoneCtrl = TextEditingController(
      text: profile.phone,
    );
    final TextEditingController bloodCtrl = TextEditingController(
      text: profile.bloodGroup,
    );
    final TextEditingController notesCtrl = TextEditingController(
      text: profile.medicalNotes,
    );

    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Update Patient Health Info'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ageCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Age',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: bloodCtrl,
                decoration: const InputDecoration(
                  labelText: 'Blood Group (e.g. O+)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Medical Notes / Allergies',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      await FirebaseService().updatePatientHealthInfo(
        uid: profile.uid,
        patientId: profile.patientId,
        age: ageCtrl.text,
        phone: phoneCtrl.text,
        bloodGroup: bloodCtrl.text,
        medicalNotes: notesCtrl.text,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Patient profile updated for doctor lookup.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    final List<MedicineSchedule> todaySchedules = schedules
        .where((s) => s.enabled && s.occursOnWeekday(now.weekday))
        .toList()
      ..sort((a, b) => a.minutesFromMidnight.compareTo(b.minutesFromMidnight));

    final List<ReminderLog> todayCompleted = history.where((ReminderLog log) {
      final DateTime d = log.dateTime;
      return log.status == AppConstants.statusCompleted &&
          d.year == now.year &&
          d.month == now.month &&
          d.day == now.day;
    }).toList();

    final Set<String> completedTodayIds =
        todayCompleted.map((e) => e.scheduleId).toSet();

    final int pendingTodayCount = todaySchedules
        .where((s) => !completedTodayIds.contains(s.id))
        .length;

    final MedicineSchedule? nextReminder = _findNextReminder(now, schedules);
    final bool espOnline = device.isRecentlyOnline;

    return RefreshIndicator(
      onRefresh: () async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Welcome + ESP32 Connection Banner
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primaryTeal, AppColors.primaryBlue],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryTeal.withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hello, ${profile.name}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap: () {
                              Clipboard.setData(
                                ClipboardData(text: profile.patientId),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Copied Patient ID: ${profile.patientId}',
                                  ),
                                ),
                              );
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Patient ID: ${profile.patientId}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white.withValues(alpha: 0.95),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.copy_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 10,
                            color: espOnline
                                ? const Color(0xFF69F0AE)
                                : const Color(0xFFFFD54F),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            espOnline ? 'ESP32 Online' : 'ESP32 Offline',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.alarm_on_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: nextReminder == null
                            ? const Text(
                                'No upcoming active reminders. Tap + to add a medicine.',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Next Medicine Reminder',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${nextReminder.medicineName} • Box ${nextReminder.compartment} at ${nextReminder.formattedTime}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      if (nextReminder != null)
                        IconButton(
                          tooltip: 'Open Reminder',
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ReminderScreen(schedule: nextReminder),
                              ),
                            );
                          },
                          icon: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (device.alertActive && device.activeCompartment > 0) ...[
            const SizedBox(height: 12),
            _ActiveAlertBanner(device: device, schedules: schedules),
          ],

          const SizedBox(height: 14),

          // Doctor Appointment Booking + Health Profile Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppColors.softBlueSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.medical_services_rounded,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Doctor Consultation',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Book an appointment or update your health info',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  BookAppointmentScreen(profile: profile),
                            ),
                          );
                        },
                        icon: const Icon(Icons.calendar_month_rounded, size: 18),
                        label: const Text('Book Appointment'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () => _showEditHealthInfoDialog(context),
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('Health Info'),
                    ),
                  ],
                ),
                StreamBuilder<List<AppointmentRecord>>(
                  stream: FirebaseService()
                      .watchPatientAppointments(profile.patientId),
                  builder: (
                    BuildContext context,
                    AsyncSnapshot<List<AppointmentRecord>> apptSnap,
                  ) {
                    final List<AppointmentRecord> appts =
                        (apptSnap.data ?? <AppointmentRecord>[])
                            .reversed
                            .take(3)
                            .toList();
                    if (appts.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 10),
                        const Divider(color: AppColors.border),
                        ...appts.map((AppointmentRecord a) {
                          final bool isApproved = a.status == 'confirmed';
                          final bool isRejected = a.status == 'cancelled';
                          final bool isCompleted = a.status == 'completed';

                          final String badgeLabel = isApproved
                              ? 'APPROVED'
                              : isRejected
                                  ? 'REJECTED'
                                  : isCompleted
                                      ? 'COMPLETED'
                                      : 'PENDING';
                          final Color badgeBg = isApproved
                              ? AppColors.softGreenSurface
                              : isRejected
                                  ? AppColors.softRedSurface
                                  : isCompleted
                                      ? AppColors.softBlueSurface
                                      : AppColors.softAmberSurface;
                          final Color badgeFg = isApproved
                              ? AppColors.success
                              : isRejected
                                  ? AppColors.error
                                  : isCompleted
                                      ? AppColors.primaryBlue
                                      : AppColors.warning;

                          return Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isRejected
                                  ? AppColors.softRedSurface
                                      .withValues(alpha: 0.45)
                                  : AppColors.background,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isRejected
                                    ? AppColors.error.withValues(alpha: 0.35)
                                    : AppColors.border,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      isApproved
                                          ? Icons.check_circle_rounded
                                          : isRejected
                                              ? Icons.event_busy_rounded
                                              : Icons.event_available_rounded,
                                      size: 17,
                                      color: badgeFg,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${a.doctorName} • ${DateFormat('EEE, MMM d').format(a.appointmentDate)} at ${a.timeSlot}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: badgeBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        badgeLabel,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: badgeFg,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (isApproved)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Your appointment is approved by the doctor.',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.success,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                if (isRejected) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      a.doctorNote.isNotEmpty
                                          ? a.doctorNote
                                          : 'Doctor rejected this slot. Please book on another day.',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.error,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  SizedBox(
                                    width: double.infinity,
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                BookAppointmentScreen(
                                                  profile: profile,
                                                ),
                                          ),
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.edit_calendar_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Book Another Day'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppColors.error,
                                        side: const BorderSide(
                                          color: AppColors.error,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Summary Metric Grid
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.48,
            children: [
              StatusCard(
                title: 'Total Medicines',
                value: schedules.length.toString(),
                icon: Icons.medication_outlined,
                accentColor: AppColors.primaryBlue,
                surfaceColor: AppColors.softBlueSurface,
                subtitle:
                    '${schedules.where((s) => s.enabled).length} active',
              ),
              StatusCard(
                title: 'Completed Today',
                value: todayCompleted.length.toString(),
                icon: Icons.check_circle_outline_rounded,
                accentColor: AppColors.success,
                surfaceColor: AppColors.softGreenSurface,
                subtitle: 'Acknowledged doses',
              ),
              StatusCard(
                title: 'Pending Today',
                value: pendingTodayCount.toString(),
                icon: Icons.pending_actions_rounded,
                accentColor: AppColors.warning,
                surfaceColor: AppColors.softAmberSurface,
                subtitle: '${todaySchedules.length} scheduled today',
              ),
              StatusCard(
                title: 'ESP32 Status',
                value: espOnline ? 'ON' : 'OFF',
                icon: espOnline
                    ? Icons.wifi_tethering_rounded
                    : Icons.wifi_tethering_off_rounded,
                accentColor:
                    espOnline ? AppColors.primaryTeal : AppColors.error,
                surfaceColor: espOnline
                    ? AppColors.softCyanSurface
                    : AppColors.softRedSurface,
                subtitle: device.deviceName,
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Four Compartment Status Cards
          Row(
            children: [
              const Text(
                'Compartments (1–4)',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: onOpenScheduleTab,
                child: const Text('View All'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            itemCount: AppConstants.totalCompartments,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.92,
            ),
            itemBuilder: (BuildContext context, int index) {
              final int comp = index + 1;
              final List<MedicineSchedule> compSchedules =
                  schedules.where((s) => s.compartment == comp).toList();
              final bool isCompAlerting =
                  device.alertActive && device.activeCompartment == comp;

              return CompartmentCard(
                compartmentNumber: comp,
                schedules: compSchedules,
                isAlertActive: isCompAlerting,
                onEdit: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AddMedicineScreen(
                        existingSchedules: schedules,
                        initialSchedule: compSchedules.isNotEmpty
                            ? compSchedules.first
                            : null,
                        initialCompartment: comp,
                      ),
                    ),
                  );
                },
              );
            },
          ),

          const SizedBox(height: 20),

          // Today's Medicine Schedule
          const Text(
            "Today's Medicine Schedule",
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          if (todaySchedules.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                'No medicines scheduled for today.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            )
          else
            ...todaySchedules.map((MedicineSchedule s) {
              final bool done = completedTodayIds.contains(s.id);
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.cardBackground,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: done
                        ? AppColors.softGreenSurface
                        : AppColors.softCyanSurface,
                    child: Icon(
                      done ? Icons.check_rounded : Icons.medication_rounded,
                      color: done ? AppColors.success : AppColors.primaryTeal,
                    ),
                  ),
                  title: Text(
                    s.medicineName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    'Box ${s.compartment} • ${s.formattedTime} • ${s.reminderTypeLabel}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ReminderScreen(schedule: s),
                        ),
                      );
                    },
                    child: Text(done ? 'Done' : 'Open'),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  MedicineSchedule? _findNextReminder(
    DateTime now,
    List<MedicineSchedule> all,
  ) {
    MedicineSchedule? best;
    DateTime? bestTime;
    for (final MedicineSchedule s in all) {
      final DateTime? next = s.nextOccurrenceFrom(now);
      if (next == null) continue;
      if (bestTime == null || next.isBefore(bestTime)) {
        best = s;
        bestTime = next;
      }
    }
    return best;
  }
}

class _ActiveAlertBanner extends StatelessWidget {
  const _ActiveAlertBanner({required this.device, required this.schedules});

  final MediGlowDevice device;
  final List<MedicineSchedule> schedules;

  @override
  Widget build(BuildContext context) {
    final MedicineSchedule fallback = schedules.firstWhere(
      (s) => s.compartment == device.activeCompartment,
      orElse: () => MedicineSchedule(
        id: 'active_${device.activeCompartment}',
        medicineName: device.activeMedicineName.isNotEmpty
            ? device.activeMedicineName
            : 'Compartment ${device.activeCompartment}',
        compartment: device.activeCompartment,
        enabled: true,
        hour: DateTime.now().hour,
        minute: DateTime.now().minute,
        reminderType: device.activeReminderType == 'none'
            ? AppConstants.reminderNormal
            : device.activeReminderType,
        durationSeconds: 15,
        days: const <int>[1, 2, 3, 4, 5, 6, 7],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.softAmberSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_active_rounded,
            color: AppColors.warning,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Box ${device.activeCompartment} Alerting Now',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  device.activeMedicineName.isNotEmpty
                      ? device.activeMedicineName
                      : 'LED & Buzzer active',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () async {
              await FirebaseService().sendStopCommand(
                compartment: device.activeCompartment,
              );
            },
            child: const Text('Stop'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReminderScreen(schedule: fallback),
                ),
              );
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
            child: const Text('Respond'),
          ),
        ],
      ),
    );
  }
}
