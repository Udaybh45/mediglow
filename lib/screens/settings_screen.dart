import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/device_model.dart';
import '../services/auth_service.dart';
import '../services/firebase_service.dart';
import '../services/notification_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_constants.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.profile,
    required this.device,
  });

  final UserProfile profile;
  final MediGlowDevice device;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final FirebaseService _firebaseService = FirebaseService();
  final AuthService _authService = AuthService();

  bool _exactAlarmAllowed = false;
  int _testCompartment = 1;
  String _testReminderType = AppConstants.reminderBeforeBreakfast;

  @override
  void initState() {
    super.initState();
    _refreshExactAlarmStatus();
  }

  Future<void> _refreshExactAlarmStatus() async {
    final bool allowed =
        await NotificationService.instance.canScheduleExactAlarms();
    if (mounted) {
      setState(() => _exactAlarmAllowed = allowed);
    }
  }

  Future<void> _sendEsp32TestAlert() async {
    try {
      await _firebaseService.sendTriggerCommand(
        compartment: _testCompartment,
        reminderType: _testReminderType,
        durationSeconds: 10,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sent test command to Box $_testCompartment (${AppConstants.reminderTypeLabel(_testReminderType)}).',
          ),
          backgroundColor: AppColors.primaryTeal,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send ESP32 command: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _stopEsp32Alert() async {
    await _firebaseService.sendStopCommand(compartment: _testCompartment);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Stop command sent to ESP32.'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool espOnline = widget.device.isRecentlyOnline;
    final DateTime? lastSeen = widget.device.lastSeenDateTime;
    final String lastSeenText = lastSeen == null
        ? 'Never connected'
        : DateFormat('MMM d, h:mm:ss a').format(lastSeen);
    final List<String> allowedTestTypes =
        AppConstants.allowedReminderTypesForCompartment(_testCompartment);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // User Profile
        _SettingsCard(
          title: 'User Profile',
          icon: Icons.person_outline_rounded,
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: AppColors.softCyanSurface,
                  child: Text(
                    widget.profile.name.isNotEmpty
                        ? widget.profile.name[0].toUpperCase()
                        : 'M',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryTeal,
                    ),
                  ),
                ),
                title: Text(
                  widget.profile.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${widget.profile.email}\nPatient ID: ${widget.profile.patientId}',
                ),
                trailing: IconButton(
                  tooltip: 'Copy Patient ID',
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: widget.profile.patientId),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Copied Patient ID: ${widget.profile.patientId}',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Notification Settings
        _SettingsCard(
          title: 'Notification Settings',
          icon: Icons.notifications_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Medicine Reminder Notifications',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Works locally on your phone even if ESP32 is offline',
                ),
                activeTrackColor: AppColors.primaryTeal,
                value: widget.profile.notificationsEnabled,
                onChanged: (bool value) async {
                  await _firebaseService.updateUserPreferences(
                    uid: widget.profile.uid,
                    notificationsEnabled: value,
                  );
                },
              ),
              const Divider(color: AppColors.border),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Exact Alarm Permission'),
                subtitle: Text(
                  _exactAlarmAllowed
                      ? 'Granted (exact on-time alarms enabled)'
                      : 'Not granted (using battery-friendly inexact schedule)',
                ),
                trailing: TextButton(
                  onPressed: () async {
                    await NotificationService.instance.requestPermissions();
                    await _refreshExactAlarmStatus();
                  },
                  child: const Text('Request'),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await NotificationService.instance.requestPermissions();
                    await NotificationService.instance.showTestNotification();
                  },
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('Send Test Notification'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Device Connection Info & Hardware Test
        _SettingsCard(
          title: 'ESP32 Device Connection',
          icon: Icons.memory_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InfoRow(label: 'Device ID', value: widget.device.deviceId),
              _InfoRow(label: 'Device Name', value: widget.device.deviceName),
              _InfoRow(
                label: 'Status',
                value: espOnline ? 'Online' : 'Offline',
              ),
              _InfoRow(label: 'Last Seen', value: lastSeenText),
              _InfoRow(
                label: 'IP Address',
                value: widget.device.ipAddress.isEmpty
                    ? 'Not reported'
                    : widget.device.ipAddress,
              ),
              const SizedBox(height: 10),
              const Divider(color: AppColors.border),
              const SizedBox(height: 8),
              const Text(
                'Test ESP32 Compartment Alert',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _testCompartment,
                      decoration: const InputDecoration(
                        labelText: 'Compartment',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('Box 1')),
                        DropdownMenuItem(value: 2, child: Text('Box 2')),
                        DropdownMenuItem(value: 3, child: Text('Box 3')),
                        DropdownMenuItem(value: 4, child: Text('Box 4')),
                      ],
                      onChanged: (int? val) {
                        if (val == null) return;
                        setState(() {
                          _testCompartment = val;
                          final List<String> allowed =
                              AppConstants.allowedReminderTypesForCompartment(
                                val,
                              );
                          if (!allowed.contains(_testReminderType)) {
                            _testReminderType = allowed.first;
                          }
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _testReminderType,
                      decoration: const InputDecoration(
                        labelText: 'Pattern',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: allowedTestTypes
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(AppConstants.reminderTypeLabel(t)),
                            ),
                          )
                          .toList(),
                      onChanged: (String? val) {
                        if (val != null) {
                          setState(() => _testReminderType = val);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _sendEsp32TestAlert,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Trigger 10s'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryTeal,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _stopEsp32Alert,
                      icon: const Icon(Icons.stop_rounded),
                      label: const Text('Stop Alert'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // About MediGlow
        const _SettingsCard(
          title: 'About MediGlow',
          icon: Icons.info_outline_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${AppConstants.appName} v${AppConstants.appVersion}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'IoT Smart Medicine Reminder & Monitoring System using Flutter, Firebase Realtime Database, and ESP32.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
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
        const SizedBox(height: 24),
      ],
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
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
          Row(
            children: [
              Icon(icon, color: AppColors.primaryTeal, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
