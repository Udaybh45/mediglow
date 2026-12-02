import 'package:flutter/material.dart';

import '../models/medicine_model.dart';
import '../services/firebase_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';

/// Add or edit a medicine schedule, enforcing Compartment 1's Before/After Breakfast modes
/// and preventing overlapping schedules in the same compartment.
class AddMedicineScreen extends StatefulWidget {
  const AddMedicineScreen({
    super.key,
    required this.existingSchedules,
    this.initialSchedule,
    this.initialCompartment,
    this.deviceId = AppConstants.defaultDeviceId,
  });

  final List<MedicineSchedule> existingSchedules;
  final MedicineSchedule? initialSchedule;
  final int? initialCompartment;
  final String deviceId;

  @override
  State<AddMedicineScreen> createState() => _AddMedicineScreenState();
}

class _AddMedicineScreenState extends State<AddMedicineScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final FirebaseService _firebaseService = FirebaseService();

  late int _compartment;
  late String _reminderType;
  late TimeOfDay _selectedTime;
  late Set<int> _selectedDays;
  late int _durationSeconds;
  late bool _enabled;
  bool _saving = false;
  String? _conflictWarning;

  @override
  void initState() {
    super.initState();
    final MedicineSchedule? existing = widget.initialSchedule;
    if (existing != null) {
      _nameController.text = existing.medicineName;
      _compartment = existing.compartment;
      _reminderType = existing.reminderType;
      _selectedTime = TimeOfDay(hour: existing.hour, minute: existing.minute);
      _selectedDays = existing.days.toSet();
      _durationSeconds = existing.durationSeconds;
      _enabled = existing.enabled;
    } else {
      _compartment = widget.initialCompartment ?? 1;
      _reminderType = AppConstants.allowedReminderTypesForCompartment(
        _compartment,
      ).first;
      _selectedTime = const TimeOfDay(hour: 8, minute: 0);
      _selectedDays = <int>{1, 2, 3, 4, 5, 6, 7};
      _durationSeconds = 15;
      _enabled = true;
    }
    _recomputeConflict();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  MedicineSchedule _buildCandidateSchedule() {
    final String id =
        widget.initialSchedule?.id ??
        'med_${DateTime.now().millisecondsSinceEpoch}';
    final List<int> sortedDays = _selectedDays.toList()..sort();
    return MedicineSchedule(
      id: id,
      medicineName: _nameController.text.trim().isEmpty
          ? 'Medicine'
          : _nameController.text.trim(),
      compartment: _compartment,
      enabled: _enabled,
      hour: _selectedTime.hour,
      minute: _selectedTime.minute,
      reminderType: _reminderType,
      durationSeconds: _durationSeconds,
      days: sortedDays,
    );
  }

  void _recomputeConflict() {
    if (!_enabled || _selectedDays.isEmpty) {
      _conflictWarning = null;
      return;
    }

    final MedicineSchedule candidate = _buildCandidateSchedule();
    for (final MedicineSchedule other in widget.existingSchedules) {
      if (candidate.conflictsWith(other)) {
        _conflictWarning =
            'Conflict with "${other.medicineName}" in Compartment ${other.compartment} '
            'at ${other.formattedTime} (${other.daysSummary}). Choose another time or disable one reminder.';
        return;
      }
    }
    _conflictWarning = null;
  }

  void _onCompartmentChanged(int newCompartment) {
    setState(() {
      _compartment = newCompartment;
      final List<String> allowed =
          AppConstants.allowedReminderTypesForCompartment(newCompartment);
      if (!allowed.contains(_reminderType)) {
        _reminderType = allowed.first;
      }
      _recomputeConflict();
    });
  }

  Future<void> _pickTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      setState(() {
        _selectedTime = picked;
        _recomputeConflict();
      });
    }
  }

  Future<void> _saveMedicine() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one day of the week.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    _recomputeConflict();
    if (_conflictWarning != null) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('Schedule Conflict Detected'),
          content: Text(_conflictWarning!),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final MedicineSchedule schedule = _buildCandidateSchedule();
      await _firebaseService.saveSchedule(
        schedule,
        deviceId: widget.deviceId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.initialSchedule == null
                ? 'Medicine saved to Compartment ${schedule.compartment}!'
                : 'Medicine schedule updated!',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save medicine: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> allowedTypes =
        AppConstants.allowedReminderTypesForCompartment(_compartment);
    final bool isEditing = widget.initialSchedule != null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.cardBackground,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Text(isEditing ? 'Edit Medicine' : 'Add Medicine'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_conflictWarning != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AppColors.softRedSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.error,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _conflictWarning!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                _SectionCard(
                  title: 'Medicine Details',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Medicine Name',
                          hintText: 'e.g., Vitamin D3, Metformin 500mg',
                          prefixIcon: const Icon(Icons.medication_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        validator: (String? value) {
                          if ((value ?? '').trim().isEmpty) {
                            return 'Please enter the medicine name';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Select Physical Compartment',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: List<Widget>.generate(4, (int index) {
                          final int comp = index + 1;
                          final bool selected = _compartment == comp;
                          final Color color = AppColors.compartmentColor(comp);
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: index < 3 ? 8 : 0,
                              ),
                              child: ChoiceChip(
                                label: Center(child: Text('Box $comp')),
                                selected: selected,
                                selectedColor: color.withValues(alpha: 0.18),
                                labelStyle: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: selected
                                      ? color
                                      : AppColors.textSecondary,
                                ),
                                onSelected: (_) => _onCompartmentChanged(comp),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: 'Reminder Type',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: allowedTypes.map((String type) {
                          final bool selected = _reminderType == type;
                          return ChoiceChip(
                            label: Text(AppConstants.reminderTypeLabel(type)),
                            selected: selected,
                            selectedColor: AppColors.softCyanSurface,
                            labelStyle: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? AppColors.primaryTeal
                                  : AppColors.textSecondary,
                            ),
                            onSelected: (_) {
                              setState(() => _reminderType = type);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.softBlueSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _compartment == 1
                              ? 'Compartment 1 supports Before Breakfast & After Breakfast.\n'
                                  'Pattern: ${AppConstants.reminderPatternDescription(_reminderType)}'
                              : 'Compartment $_compartment uses Normal Reminder.\n'
                                  'Pattern: ${AppConstants.reminderPatternDescription(_reminderType)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SectionCard(
                  title: 'Time, Days & Duration',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: _pickTime,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.schedule_rounded,
                                color: AppColors.primaryTeal,
                              ),
                              const SizedBox(width: 12),
                              const Text(
                                'Reminder Time',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                AppConstants.formatTime(
                                  _selectedTime.hour,
                                  _selectedTime.minute,
                                ),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryBlue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Text(
                            'Days of the Week',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _selectedDays = <int>{1, 2, 3, 4, 5, 6, 7};
                                _recomputeConflict();
                              });
                            },
                            child: const Text('Every Day'),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: List<Widget>.generate(7, (int index) {
                          final int dayNum = index + 1;
                          final bool selected = _selectedDays.contains(dayNum);
                          return FilterChip(
                            label: Text(AppConstants.shortDayNames[index]),
                            selected: selected,
                            selectedColor: AppColors.softGreenSurface,
                            checkmarkColor: AppColors.success,
                            onSelected: (bool value) {
                              setState(() {
                                if (value) {
                                  _selectedDays.add(dayNum);
                                } else {
                                  _selectedDays.remove(dayNum);
                                }
                                _recomputeConflict();
                              });
                            },
                          );
                        }),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Text(
                            'Buzzer / LED Alert Duration',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '$_durationSeconds sec',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryTeal,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: _durationSeconds.toDouble(),
                        min: 5,
                        max: 60,
                        divisions: 11,
                        activeColor: AppColors.primaryTeal,
                        label: '$_durationSeconds s',
                        onChanged: (double value) {
                          setState(() {
                            _durationSeconds = value.round();
                            _recomputeConflict();
                          });
                        },
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Enable Reminder',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Turn off to pause this medicine without deleting it',
                        ),
                        activeTrackColor: AppColors.primaryTeal,
                        value: _enabled,
                        onChanged: (bool value) {
                          setState(() {
                            _enabled = value;
                            _recomputeConflict();
                          });
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _saving ? null : _saveMedicine,
                  icon: const Icon(Icons.save_rounded),
                  label: Text(
                    _saving
                        ? 'Saving...'
                        : (isEditing ? 'Update Medicine' : 'Save Medicine'),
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
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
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
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
