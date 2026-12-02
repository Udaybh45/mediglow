import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/device_model.dart';
import '../models/doctor_model.dart';
import '../models/medicine_model.dart';
import '../models/reminder_model.dart';
import '../services/auth_service.dart';
import '../services/firebase_service.dart';
import '../services/notification_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';
import '../widgets/medicine_card.dart';
import 'add_medicine_screen.dart';

/// Complete Doctor Portal with:
/// 1. Patient Lookup by Patient ID (profile, previous prescriptions, adherence history,
///    and live editing of the patient's MediGlow box tablet timers).
/// 2. Appointment Day Availability Manager + Day-filtered Appointment List.
/// 3. Doctor Profile & Sign Out.
class DoctorShell extends StatefulWidget {
  const DoctorShell({super.key, required this.profile});

  final UserProfile profile;

  @override
  State<DoctorShell> createState() => _DoctorShellState();
}

class _DoctorShellState extends State<DoctorShell> {
  final FirebaseService _firebaseService = FirebaseService();
  final AuthService _authService = AuthService();
  final TextEditingController _patientIdController = TextEditingController();

  int _tabIndex = 0;
  bool _searching = false;
  String? _searchError;
  PatientRecord? _selectedPatient;

  @override
  void dispose() {
    _patientIdController.dispose();
    super.dispose();
  }

  Future<void> _lookupPatient() async {
    final String query = _patientIdController.text.trim().toUpperCase();
    if (query.isEmpty) {
      setState(() => _searchError = 'Enter a Patient ID (e.g. MG-A1B2C3)');
      return;
    }

    setState(() {
      _searching = true;
      _searchError = null;
    });

    try {
      final PatientRecord? found =
          await _firebaseService.lookupPatientById(query);
      if (mounted) {
        setState(() {
          _selectedPatient = found;
          if (found == null) {
            _searchError = 'No patient found with ID "$query".';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        final String msg = e.toString();
        setState(() {
          if (msg.contains('permission-denied') ||
              msg.contains('Permission denied')) {
            _searchError =
                'Database permission denied. Please publish the latest firebase/database.rules.json in Firebase Console -> Realtime Database -> Rules.';
          } else {
            _searchError = 'Lookup failed: $msg';
          }
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _showAddPrescriptionDialog(PatientRecord patient) async {
    final TextEditingController tabletCtrl = TextEditingController();
    final TextEditingController dosageCtrl = TextEditingController();
    final TextEditingController notesCtrl = TextEditingController();
    int compartment = 1;

    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              title: Text('Add Prescription for ${patient.name}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: tabletCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Tablet / Medicine Name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: dosageCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Dosage (e.g. 1 tab before breakfast)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      initialValue: compartment,
                      decoration: const InputDecoration(
                        labelText: 'Compartment',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('Compartment 1')),
                        DropdownMenuItem(value: 2, child: Text('Compartment 2')),
                        DropdownMenuItem(value: 3, child: Text('Compartment 3')),
                        DropdownMenuItem(value: 4, child: Text('Compartment 4')),
                      ],
                      onChanged: (int? val) {
                        if (val != null) {
                          setDialogState(() => compartment = val);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Doctor Notes',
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
                  child: const Text('Save Prescription'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == true && tabletCtrl.text.trim().isNotEmpty) {
      await _firebaseService.addPrescription(
        patientId: patient.patientId,
        tabletName: tabletCtrl.text,
        dosage: dosageCtrl.text,
        compartment: compartment,
        doctorName: widget.profile.name,
        notes: notesCtrl.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Prescription added to patient record.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const List<String> titles = <String>[
      'Doctor Dashboard',
      'Appointments & Days',
      'Doctor Profile',
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.cardBackground,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Row(
          children: [
            const Icon(
              Icons.medical_services_rounded,
              color: AppColors.primaryBlue,
            ),
            const SizedBox(width: 8),
            Text(
              titles[_tabIndex],
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _buildPatientLookupTab(),
          _DoctorAppointmentsTab(doctorUid: widget.profile.uid),
          _buildDoctorSettingsTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        backgroundColor: AppColors.cardBackground,
        indicatorColor: AppColors.softBlueSurface,
        onDestinationSelected: (int idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.person_search_outlined),
            selectedIcon: Icon(
              Icons.person_search_rounded,
              color: AppColors.primaryBlue,
            ),
            label: 'Patients',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(
              Icons.event_note_rounded,
              color: AppColors.primaryBlue,
            ),
            label: 'Appointments',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(
              Icons.settings_rounded,
              color: AppColors.primaryBlue,
            ),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildPatientLookupTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Welcome Header + Patient ID Search
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primaryBlue, AppColors.primaryTeal],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome, ${widget.profile.name}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.profile.specialization} • Doctor ID: ${widget.profile.doctorId}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy Doctor ID',
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: widget.profile.doctorId),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Copied Doctor ID: ${widget.profile.doctorId}',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _patientIdController,
                      textCapitalization: TextCapitalization.characters,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Enter Patient ID (e.g. MG-A1B2C3)',
                        filled: true,
                        fillColor: Colors.white,
                        prefixIcon: const Icon(Icons.badge_outlined),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => _lookupPatient(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _searching ? null : _lookupPatient,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.primaryBlue,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 15,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _searching
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Find',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_searchError != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.softRedSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _searchError!,
              style: const TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (_selectedPatient == null)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: const Column(
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 46,
                  color: AppColors.primaryBlue,
                ),
                SizedBox(height: 10),
                Text(
                  'Enter a Patient ID above',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Ask your patient for the Patient ID shown on their MediGlow Home Dashboard (e.g. MG-XXXXXX) to view their details, previous prescriptions, dose logs, appointments, and edit their tablet timers.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
              ],
            ),
          )
        else
          _buildSelectedPatientWorkspace(_selectedPatient!),
      ],
    );
  }

  Widget _buildSelectedPatientWorkspace(PatientRecord patient) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Patient Information + Device Status
        StreamBuilder<MediGlowDevice>(
          stream: _firebaseService.watchDevice(patient.deviceId),
          builder: (
            BuildContext context,
            AsyncSnapshot<MediGlowDevice> devSnap,
          ) {
            final MediGlowDevice device =
                devSnap.data ?? MediGlowDevice.empty();
            final bool online = device.isRecentlyOnline;

            return Container(
              padding: const EdgeInsets.all(16),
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
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppColors.softBlueSurface,
                        child: Text(
                          patient.name.isNotEmpty
                              ? patient.name[0].toUpperCase()
                              : 'P',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              patient.name,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              'Patient ID: ${patient.patientId} • ${patient.email}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: online
                              ? AppColors.softGreenSurface
                              : AppColors.softRedSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          online ? 'Box Online' : 'Box Offline',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: online ? AppColors.success : AppColors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(color: AppColors.border),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      _MiniDetail(label: 'Age', value: patient.age),
                      _MiniDetail(
                        label: 'Blood Group',
                        value: patient.bloodGroup,
                      ),
                      _MiniDetail(label: 'Phone', value: patient.phone),
                      _MiniDetail(label: 'Device', value: patient.deviceId),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.softCyanSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Medical Notes: ${patient.medicalNotes}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),

        // 2. Active MediGlow Tablet Timers (Editable by Doctor)
        StreamBuilder<List<MedicineSchedule>>(
          stream: _firebaseService.watchSchedules(patient.deviceId),
          builder: (
            BuildContext context,
            AsyncSnapshot<List<MedicineSchedule>> schedSnap,
          ) {
            final List<MedicineSchedule> schedules =
                schedSnap.data ?? <MedicineSchedule>[];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Patient Tablet Timers (MediGlow Box)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => AddMedicineScreen(
                              existingSchedules: schedules,
                              deviceId: patient.deviceId,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Timer'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (schedules.isEmpty)
                  const Text(
                    'No active tablet timers configured on this patient box yet.',
                    style: TextStyle(color: AppColors.textSecondary),
                  )
                else
                  ...schedules.map((MedicineSchedule s) {
                    return MedicineCard(
                      schedule: s,
                      onToggle: (bool enabled) async {
                        await _firebaseService.setScheduleEnabled(
                          s.id,
                          enabled,
                          deviceId: patient.deviceId,
                        );
                      },
                      onEdit: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => AddMedicineScreen(
                              existingSchedules: schedules,
                              initialSchedule: s,
                              deviceId: patient.deviceId,
                            ),
                          ),
                        );
                      },
                      onDelete: () async {
                        await _firebaseService.deleteSchedule(
                          s.id,
                          deviceId: patient.deviceId,
                        );
                      },
                    );
                  }),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // 3. Previous Prescription Tablets
        StreamBuilder<List<PrescriptionRecord>>(
          stream: _firebaseService.watchPrescriptions(patient.patientId),
          builder: (
            BuildContext context,
            AsyncSnapshot<List<PrescriptionRecord>> rxSnap,
          ) {
            final List<PrescriptionRecord> prescriptions =
                rxSnap.data ?? <PrescriptionRecord>[];
            return Container(
              padding: const EdgeInsets.all(16),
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
                      const Expanded(
                        child: Text(
                          'Previous Prescriptions',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _showAddPrescriptionDialog(patient),
                        icon: const Icon(Icons.note_add_outlined, size: 18),
                        label: const Text('Add Rx'),
                      ),
                    ],
                  ),
                  if (prescriptions.isEmpty)
                    const Text(
                      'No previous prescriptions recorded yet.',
                      style: TextStyle(color: AppColors.textSecondary),
                    )
                  else
                    ...prescriptions.map((PrescriptionRecord rx) {
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: AppColors.softBlueSurface,
                          child: Text(
                            'B${rx.compartment}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ),
                        title: Text(
                          rx.tabletName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${rx.dosage}\nPrescribed by ${rx.doctorName} on ${DateFormat('MMM d, yyyy').format(rx.dateTime)}'
                          '${rx.notes.isNotEmpty ? '\nNote: ${rx.notes}' : ''}',
                        ),
                      );
                    }),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),

        // 4. Recent Dose Adherence Logs
        StreamBuilder<List<ReminderLog>>(
          stream: _firebaseService.watchHistory(patient.deviceId),
          builder: (
            BuildContext context,
            AsyncSnapshot<List<ReminderLog>> histSnap,
          ) {
            final List<ReminderLog> logs =
                (histSnap.data ?? <ReminderLog>[]).take(6).toList();
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Recent Medicine Adherence',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (logs.isEmpty)
                    const Text(
                      'No dose logs recorded yet.',
                      style: TextStyle(color: AppColors.textSecondary),
                    )
                  else
                    ...logs.map((ReminderLog log) {
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${log.medicineName} (Box ${log.compartment})',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          DateFormat('MMM d, h:mm a').format(log.dateTime),
                        ),
                        trailing: Chip(
                          label: Text(
                            log.status.toUpperCase(),
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),

        // 5. Patient Appointments
        StreamBuilder<List<AppointmentRecord>>(
          stream: _firebaseService.watchPatientAppointments(patient.patientId),
          builder: (
            BuildContext context,
            AsyncSnapshot<List<AppointmentRecord>> apptSnap,
          ) {
            final List<AppointmentRecord> appts =
                apptSnap.data ?? <AppointmentRecord>[];
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Patient Appointments',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (appts.isEmpty)
                    const Text(
                      'No appointments booked for this patient.',
                      style: TextStyle(color: AppColors.textSecondary),
                    )
                  else
                    ...appts.map((AppointmentRecord appt) {
                      return _AppointmentActionTile(
                        appointment: appt,
                        onUpdateStatus: (String newStatus, String note) async {
                          await _firebaseService.updateAppointmentStatus(
                            appointment: appt,
                            status: newStatus,
                            doctorNote: note,
                          );
                        },
                      );
                    }),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildDoctorSettingsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(
              backgroundColor: AppColors.softBlueSurface,
              child: Icon(
                Icons.medical_services_rounded,
                color: AppColors.primaryBlue,
              ),
            ),
            title: Text(
              widget.profile.name,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              'Doctor ID: ${widget.profile.doctorId}\n'
              '${widget.profile.specialization}\n'
              '${widget.profile.email}',
            ),
            trailing: IconButton(
              tooltip: 'Copy Doctor ID',
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(text: widget.profile.doctorId),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Copied Doctor ID: ${widget.profile.doctorId}',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.copy_rounded),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () async {
            await NotificationService.instance.cancelAll();
            await _authService.signOut();
          },
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign Out'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.error,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }
}

class _DoctorAppointmentsTab extends StatefulWidget {
  const _DoctorAppointmentsTab({required this.doctorUid});

  final String doctorUid;

  @override
  State<_DoctorAppointmentsTab> createState() => _DoctorAppointmentsTabState();
}

class _DoctorAppointmentsTabState extends State<_DoctorAppointmentsTab> {
  final FirebaseService _firebaseService = FirebaseService();
  final TextEditingController _hoursController = TextEditingController();

  int _filterWeekday = 0; // 0 = All days, 1..7 = Mon..Sun
  bool _initialized = false;
  Set<int> _availableDays = <int>{1, 2, 3, 4, 5};
  bool _savingAvailability = false;

  @override
  void dispose() {
    _hoursController.dispose();
    super.dispose();
  }

  Future<void> _saveAvailability() async {
    setState(() => _savingAvailability = true);
    try {
      await _firebaseService.updateDoctorAvailability(
        doctorUid: widget.doctorUid,
        availableDays: _availableDays.toList(),
        clinicHours: _hoursController.text.isEmpty
            ? '09:00 AM - 05:00 PM'
            : _hoursController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment days updated! Patients can now see them.'),
          backgroundColor: AppColors.success,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingAvailability = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DoctorProfile?>(
      stream: _firebaseService.watchDoctor(widget.doctorUid),
      builder: (BuildContext context, AsyncSnapshot<DoctorProfile?> docSnap) {
        final DoctorProfile? doc = docSnap.data;
        if (doc != null && !_initialized) {
          _initialized = true;
          _availableDays = doc.availableDays.toSet();
          _hoursController.text = doc.clinicHours;
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Doctor Appointment Days Decider
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Decide Your Appointment Days',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Select the days of the week when patients can book appointments with you:',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: List<Widget>.generate(7, (int index) {
                      final int dayNum = index + 1;
                      final bool selected = _availableDays.contains(dayNum);
                      return FilterChip(
                        label: Text(AppConstants.shortDayNames[index]),
                        selected: selected,
                        selectedColor: AppColors.softGreenSurface,
                        checkmarkColor: AppColors.success,
                        onSelected: (bool val) {
                          setState(() {
                            if (val) {
                              _availableDays.add(dayNum);
                            } else {
                              _availableDays.remove(dayNum);
                            }
                          });
                        },
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _hoursController,
                    decoration: InputDecoration(
                      labelText: 'Clinic Hours',
                      hintText: '09:00 AM - 05:00 PM',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _savingAvailability ? null : _saveAvailability,
                      icon: const Icon(Icons.save_rounded),
                      label: Text(
                        _savingAvailability
                            ? 'Saving...'
                            : 'Save Appointment Days',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Filter Appointments by Day
            const Text(
              'Booked Appointments by Day',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All Days'),
                    selected: _filterWeekday == 0,
                    onSelected: (_) => setState(() => _filterWeekday = 0),
                  ),
                  const SizedBox(width: 6),
                  ...List<Widget>.generate(7, (int idx) {
                    final int day = idx + 1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(AppConstants.shortDayNames[idx]),
                        selected: _filterWeekday == day,
                        onSelected: (_) => setState(() => _filterWeekday = day),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 10),
            StreamBuilder<List<AppointmentRecord>>(
              stream: _firebaseService.watchDoctorAppointments(widget.doctorUid),
              builder: (
                BuildContext context,
                AsyncSnapshot<List<AppointmentRecord>> apptSnap,
              ) {
                final List<AppointmentRecord> all =
                    apptSnap.data ?? <AppointmentRecord>[];
                final List<AppointmentRecord> filtered = _filterWeekday == 0
                    ? all
                    : all.where((a) => a.weekday == _filterWeekday).toList();

                if (filtered.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.cardBackground,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Text(
                      'No appointments found for the selected day.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  );
                }

                return Column(
                  children: filtered.map((AppointmentRecord appt) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.cardBackground,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: _AppointmentActionTile(
                        appointment: appt,
                        onUpdateStatus: (String newStatus, String note) async {
                          await _firebaseService.updateAppointmentStatus(
                            appointment: appt,
                            status: newStatus,
                            doctorNote: note,
                          );
                        },
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _AppointmentActionTile extends StatelessWidget {
  const _AppointmentActionTile({
    required this.appointment,
    required this.onUpdateStatus,
  });

  final AppointmentRecord appointment;
  final Future<void> Function(String status, String note) onUpdateStatus;

  Future<void> _showRejectDialog(BuildContext context) async {
    final TextEditingController noteCtrl = TextEditingController(
      text: 'Doctor unavailable on this day. Please book on another day.',
    );
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Reject Appointment?'),
        content: TextField(
          controller: noteCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Message for Patient',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Reject & Notify'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onUpdateStatus('cancelled', noteCtrl.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String dateText = DateFormat(
      'EEE, MMM d, yyyy',
    ).format(appointment.appointmentDate);

    final String statusLabel;
    final Color statusBg;
    final Color statusFg;
    switch (appointment.status) {
      case 'confirmed':
        statusLabel = 'APPROVED';
        statusBg = AppColors.softGreenSurface;
        statusFg = AppColors.success;
        break;
      case 'cancelled':
        statusLabel = 'REJECTED';
        statusBg = AppColors.softRedSurface;
        statusFg = AppColors.error;
        break;
      case 'completed':
        statusLabel = 'COMPLETED';
        statusBg = AppColors.softBlueSurface;
        statusFg = AppColors.primaryBlue;
        break;
      default:
        statusLabel = 'PENDING';
        statusBg = AppColors.softAmberSurface;
        statusFg = AppColors.warning;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${appointment.patientName} (${appointment.patientId})',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: statusFg,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '$dateText • ${appointment.timeSlot}',
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.primaryBlue,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (appointment.reason.isNotEmpty)
          Text(
            'Reason: ${appointment.reason}',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            if (appointment.status == 'pending' ||
                appointment.status == 'cancelled')
              FilledButton.tonal(
                onPressed: () =>
                    onUpdateStatus('confirmed', 'Appointment approved'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.softGreenSurface,
                  foregroundColor: AppColors.success,
                ),
                child: const Text('Approve'),
              ),
            if (appointment.status != 'completed')
              OutlinedButton(
                onPressed: () => onUpdateStatus('completed', ''),
                child: const Text('Complete'),
              ),
            if (appointment.status != 'cancelled' &&
                appointment.status != 'completed')
              TextButton(
                onPressed: () => _showRejectDialog(context),
                child: const Text(
                  'Reject',
                  style: TextStyle(color: AppColors.error),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _MiniDetail extends StatelessWidget {
  const _MiniDetail({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}
