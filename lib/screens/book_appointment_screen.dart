import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/doctor_model.dart';
import '../services/firebase_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';

/// Allows a patient to browse registered doctors, view their appointment days,
/// and book an appointment.
class BookAppointmentScreen extends StatefulWidget {
  const BookAppointmentScreen({
    super.key,
    required this.profile,
  });

  final UserProfile profile;

  @override
  State<BookAppointmentScreen> createState() => _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends State<BookAppointmentScreen> {
  final FirebaseService _firebaseService = FirebaseService();
  final TextEditingController _reasonController = TextEditingController();

  DoctorProfile? _selectedDoctor;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String _selectedTimeSlot = '10:30 AM';
  bool _submitting = false;

  static const List<String> _timeSlots = <String>[
    '09:30 AM',
    '10:30 AM',
    '12:00 PM',
    '02:30 PM',
    '04:00 PM',
    '05:30 PM',
  ];

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submitBooking() async {
    final DoctorProfile? doctor = _selectedDoctor;
    if (doctor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a doctor first.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    if (!doctor.availableDays.contains(_selectedDate.weekday)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${doctor.name} is available on ${doctor.availableDaysSummary}. Please pick an available day.',
          ),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final AppointmentRecord appt = AppointmentRecord(
        id: '',
        patientId: widget.profile.patientId,
        patientUid: widget.profile.uid,
        patientName: widget.profile.name,
        doctorUid: doctor.uid,
        doctorName: doctor.name,
        specialization: doctor.specialization,
        dateMillis: DateTime(
          _selectedDate.year,
          _selectedDate.month,
          _selectedDate.day,
        ).millisecondsSinceEpoch,
        weekday: _selectedDate.weekday,
        timeSlot: _selectedTimeSlot,
        reason: _reasonController.text.trim().isEmpty
            ? 'Routine checkup & medicine review'
            : _reasonController.text.trim(),
        status: 'pending',
        createdBy: 'patient',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );

      await _firebaseService.bookAppointment(appt);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Appointment requested with ${doctor.name} for ${DateFormat('EEE, MMM d').format(_selectedDate)} at $_selectedTimeSlot.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to book appointment: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.cardBackground,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: const Text('Book Doctor Appointment'),
      ),
      body: StreamBuilder<List<DoctorProfile>>(
        stream: _firebaseService.watchDoctors(),
        builder: (
          BuildContext context,
          AsyncSnapshot<List<DoctorProfile>> snap,
        ) {
          final List<DoctorProfile> doctors = snap.data ?? <DoctorProfile>[];
          if (_selectedDoctor == null && doctors.isNotEmpty) {
            _selectedDoctor = doctors.first;
          } else if (_selectedDoctor != null) {
            for (final DoctorProfile d in doctors) {
              if (d.uid == _selectedDoctor!.uid) {
                _selectedDoctor = d;
                break;
              }
            }
          }

          if (doctors.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card(
                  color: AppColors.cardBackground,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: AppColors.border),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.medical_services_outlined,
                          size: 46,
                          color: AppColors.primaryBlue,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'No Doctors Registered Yet',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Sign out and register a Doctor account (Create Account -> Doctor) to appear here for appointments.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          final DoctorProfile doctor = _selectedDoctor!;
          final bool dayMatches =
              doctor.availableDays.contains(_selectedDate.weekday);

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select Doctor',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: doctor.uid,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        isDense: true,
                      ),
                      items: doctors.map((DoctorProfile d) {
                        return DropdownMenuItem<String>(
                          value: d.uid,
                          child: Text('${d.name} (${d.specialization})'),
                        );
                      }).toList(),
                      onChanged: (String? uid) {
                        if (uid == null) return;
                        setState(() {
                          _selectedDoctor = doctors.firstWhere(
                            (d) => d.uid == uid,
                          );
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.softCyanSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Available Days: ${doctor.availableDaysSummary}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryTeal,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Clinic Hours: ${doctor.clinicHours}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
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
                      'Appointment Date & Time',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: dayMatches
                                ? AppColors.border
                                : AppColors.warning,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              color: AppColors.primaryBlue,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              DateFormat('EEEE, MMM d, yyyy')
                                  .format(_selectedDate),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            const Text(
                              'Change',
                              style: TextStyle(
                                color: AppColors.primaryTeal,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!dayMatches) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Warning: ${AppConstants.shortDayNames[_selectedDate.weekday - 1]} is not in ${doctor.name}\'s appointment days (${doctor.availableDaysSummary}).',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.warning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      'Preferred Time Slot',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _timeSlots.map((String slot) {
                        final bool selected = _selectedTimeSlot == slot;
                        return ChoiceChip(
                          label: Text(slot),
                          selected: selected,
                          selectedColor: AppColors.softBlueSurface,
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? AppColors.primaryBlue
                                : AppColors.textSecondary,
                          ),
                          onSelected: (_) {
                            setState(() => _selectedTimeSlot = slot);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _reasonController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Reason / Symptoms',
                        hintText:
                            'e.g. Fever follow-up, tablet timer adjustment',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _submitting ? null : _submitBooking,
                icon: const Icon(Icons.event_available_rounded),
                label: Text(
                  _submitting ? 'Booking...' : 'Confirm Appointment Request',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryTeal,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
