import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/reminder_model.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.history});

  final List<ReminderLog> history;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final List<ReminderLog> filtered = _filter == 'all'
        ? widget.history
        : widget.history.where((log) => log.status == _filter).toList();

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              _buildFilterChip('all', 'All (${widget.history.length})'),
              const SizedBox(width: 8),
              _buildFilterChip(
                AppConstants.statusCompleted,
                'Completed',
              ),
              const SizedBox(width: 8),
              _buildFilterChip(
                AppConstants.statusMissed,
                'Missed',
              ),
              const SizedBox(width: 8),
              _buildFilterChip(
                AppConstants.statusSnoozed,
                'Snoozed',
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No reminder logs yet. Acknowledge or snooze a reminder to record your medication history.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  itemBuilder: (BuildContext context, int index) {
                    final ReminderLog log = filtered[index];
                    return _HistoryCard(log: log);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final bool selected = _filter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.softCyanSurface,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w700,
        color: selected ? AppColors.primaryTeal : AppColors.textSecondary,
      ),
      onSelected: (_) => setState(() => _filter = value),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.log});

  final ReminderLog log;

  @override
  Widget build(BuildContext context) {
    final String formattedDate = DateFormat(
      'MMM d, yyyy • h:mm a',
    ).format(log.dateTime);

    final Color statusColor;
    final Color statusBg;
    final IconData statusIcon;
    final String statusLabel;

    switch (log.status) {
      case AppConstants.statusCompleted:
        statusColor = AppColors.success;
        statusBg = AppColors.softGreenSurface;
        statusIcon = Icons.check_circle_rounded;
        statusLabel = 'Completed';
        break;
      case AppConstants.statusSnoozed:
        statusColor = AppColors.warning;
        statusBg = AppColors.softAmberSurface;
        statusIcon = Icons.snooze_rounded;
        statusLabel = 'Snoozed';
        break;
      case AppConstants.statusMissed:
      default:
        statusColor = AppColors.error;
        statusBg = AppColors.softRedSurface;
        statusIcon = Icons.cancel_outlined;
        statusLabel = 'Missed';
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: statusBg,
            child: Icon(statusIcon, color: statusColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  log.medicineName,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Compartment ${log.compartment} • ${log.reminderTypeLabel}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$formattedDate (Scheduled ${log.scheduledTime})',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
