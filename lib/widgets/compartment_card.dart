import 'package:flutter/material.dart';

import '../models/medicine_model.dart';
import '../utils/app_colors.dart';

/// Displays status and schedules for one of the 4 physical MediGlow compartments.
class CompartmentCard extends StatelessWidget {
  const CompartmentCard({
    super.key,
    required this.compartmentNumber,
    required this.schedules,
    required this.isAlertActive,
    required this.onEdit,
  });

  final int compartmentNumber;
  final List<MedicineSchedule> schedules;
  final bool isAlertActive;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final Color compColor = AppColors.compartmentColor(compartmentNumber);
    final List<MedicineSchedule> activeSchedules =
        schedules.where((s) => s.enabled).toList();
    final MedicineSchedule? primary =
        activeSchedules.isNotEmpty
            ? activeSchedules.first
            : (schedules.isNotEmpty ? schedules.first : null);

    final String statusText;
    final Color statusBg;
    final Color statusFg;
    if (isAlertActive) {
      statusText = 'Alerting Now';
      statusBg = AppColors.softAmberSurface;
      statusFg = AppColors.warning;
    } else if (activeSchedules.isNotEmpty) {
      statusText = 'Active';
      statusBg = AppColors.softGreenSurface;
      statusFg = AppColors.success;
    } else if (schedules.isNotEmpty) {
      statusText = 'Paused';
      statusBg = AppColors.softBlueSurface;
      statusFg = AppColors.primaryBlue;
    } else {
      statusText = 'Empty';
      statusBg = const Color(0xFFF1F5F9);
      statusFg = AppColors.textSecondary;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isAlertActive ? AppColors.warning : AppColors.border,
          width: isAlertActive ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.textPrimary.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: compColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Box $compartmentNumber',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: compColor,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (primary == null) ...[
            const Text(
              'No medicine assigned',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              compartmentNumber == 1
                  ? 'Supports Before & After Breakfast'
                  : 'Tap Add to assign medicine',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ] else ...[
            Text(
              primary.medicineName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  primary.formattedTime,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              schedules.length > 1
                  ? '${primary.reminderTypeLabel} (+${schedules.length - 1} more)'
                  : primary.reminderTypeLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: compColor,
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onEdit,
              icon: Icon(
                primary == null ? Icons.add_rounded : Icons.edit_rounded,
                size: 16,
              ),
              label: Text(primary == null ? 'Assign' : 'Edit'),
              style: OutlinedButton.styleFrom(
                foregroundColor: compColor,
                side: BorderSide(color: compColor.withValues(alpha: 0.4)),
                padding: const EdgeInsets.symmetric(vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
