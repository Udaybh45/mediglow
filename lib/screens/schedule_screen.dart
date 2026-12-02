import 'package:flutter/material.dart';

import '../models/medicine_model.dart';
import '../services/firebase_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';
import '../widgets/medicine_card.dart';
import 'add_medicine_screen.dart';
import 'reminder_screen.dart';

class ScheduleScreen extends StatelessWidget {
  const ScheduleScreen({super.key, required this.schedules});

  final List<MedicineSchedule> schedules;

  Future<void> _confirmDelete(
    BuildContext context,
    MedicineSchedule schedule,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Delete Medicine Schedule?'),
        content: Text(
          'Remove "${schedule.medicineName}" from Compartment ${schedule.compartment}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await FirebaseService().deleteSchedule(schedule.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.softBlueSurface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: AppColors.primaryBlue),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Compartment 1 supports Before Breakfast & After Breakfast reminders. Compartments 2, 3, and 4 use Normal reminders.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (int comp = 1; comp <= AppConstants.totalCompartments; comp++) ...[
          _CompartmentHeader(
            compartment: comp,
            onAdd: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AddMedicineScreen(
                    existingSchedules: schedules,
                    initialCompartment: comp,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          ..._buildCompartmentSchedules(context, comp),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  List<Widget> _buildCompartmentSchedules(
    BuildContext context,
    int compartment,
  ) {
    final List<MedicineSchedule> items =
        schedules.where((s) => s.compartment == compartment).toList();

    if (items.isEmpty) {
      return <Widget>[
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cardBackground,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            'No schedule assigned to Compartment $compartment yet.',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
      ];
    }

    return items.map((MedicineSchedule s) {
      return MedicineCard(
        schedule: s,
        onToggle: (bool enabled) async {
          await FirebaseService().setScheduleEnabled(s.id, enabled);
        },
        onEdit: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AddMedicineScreen(
                existingSchedules: schedules,
                initialSchedule: s,
              ),
            ),
          );
        },
        onDelete: () => _confirmDelete(context, s),
        onTriggerReminder: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ReminderScreen(schedule: s),
            ),
          );
        },
      );
    }).toList();
  }
}

class _CompartmentHeader extends StatelessWidget {
  const _CompartmentHeader({
    required this.compartment,
    required this.onAdd,
  });

  final int compartment;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final Color color = AppColors.compartmentColor(compartment);
    return Row(
      children: [
        Container(
          width: 10,
          height: 22,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          compartment == 1
              ? 'Compartment 1 (Before / After Breakfast)'
              : 'Compartment $compartment (Normal)',
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add'),
        ),
      ],
    );
  }
}
