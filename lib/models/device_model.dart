import '../utils/app_constants.dart';

/// Represents the MediGlow ESP32 hardware state in Firebase Realtime Database.
class MediGlowDevice {
  const MediGlowDevice({
    required this.deviceId,
    required this.deviceName,
    required this.ownerUid,
    required this.online,
    required this.lastSeen,
    required this.ipAddress,
    required this.activeCompartment,
    required this.activeMedicineName,
    required this.activeReminderType,
    required this.alertActive,
    required this.lastUpdated,
  });

  final String deviceId;
  final String deviceName;
  final String ownerUid;
  final bool online;
  final int lastSeen;
  final String ipAddress;
  final int activeCompartment;
  final String activeMedicineName;
  final String activeReminderType;
  final bool alertActive;
  final int lastUpdated;

  factory MediGlowDevice.empty() {
    return const MediGlowDevice(
      deviceId: AppConstants.defaultDeviceId,
      deviceName: AppConstants.defaultDeviceName,
      ownerUid: '',
      online: false,
      lastSeen: 0,
      ipAddress: '',
      activeCompartment: 0,
      activeMedicineName: '',
      activeReminderType: 'none',
      alertActive: false,
      lastUpdated: 0,
    );
  }

  /// True when the ESP32 reported `online: true` and sent a heartbeat recently (<= 60s).
  bool get isRecentlyOnline {
    if (!online || lastSeen <= 0) return false;
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    return (nowMs - lastSeen).abs() <= 60000;
  }

  DateTime? get lastSeenDateTime =>
      lastSeen > 0 ? DateTime.fromMillisecondsSinceEpoch(lastSeen) : null;

  factory MediGlowDevice.fromMap(
    String deviceId,
    Map<dynamic, dynamic>? map,
  ) {
    if (map == null) return MediGlowDevice.empty();

    final Map<dynamic, dynamic> connection =
        map['connection'] is Map ? map['connection'] as Map : const {};
    final Map<dynamic, dynamic> status =
        map['status'] is Map ? map['status'] as Map : const {};

    return MediGlowDevice(
      deviceId: deviceId,
      deviceName:
          (map['deviceName'] as String?) ?? AppConstants.defaultDeviceName,
      ownerUid: (map['ownerUid'] as String?) ?? '',
      online: connection['online'] == true,
      lastSeen: (connection['lastSeen'] as num?)?.toInt() ?? 0,
      ipAddress: (connection['ipAddress'] as String?) ?? '',
      activeCompartment: (status['activeCompartment'] as num?)?.toInt() ?? 0,
      activeMedicineName: (status['activeMedicineName'] as String?) ?? '',
      activeReminderType:
          (status['activeReminderType'] as String?) ?? 'none',
      alertActive: status['alertActive'] == true,
      lastUpdated: (status['lastUpdated'] as num?)?.toInt() ?? 0,
    );
  }
}
