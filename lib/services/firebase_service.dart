import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../models/device_model.dart';
import '../models/doctor_model.dart';
import '../models/medicine_model.dart';
import '../models/reminder_model.dart';
import '../utils/app_constants.dart';

/// User profile stored under `/users/{uid}`.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.patientId,
    required this.doctorId,
    required this.deviceId,
    required this.specialization,
    required this.age,
    required this.phone,
    required this.bloodGroup,
    required this.medicalNotes,
    required this.notificationsEnabled,
  });

  final String uid;
  final String name;
  final String email;
  final String role; // 'patient' or 'doctor'
  final String patientId;
  final String doctorId;
  final String deviceId;
  final String specialization;
  final String age;
  final String phone;
  final String bloodGroup;
  final String medicalNotes;
  final bool notificationsEnabled;

  bool get isDoctor => role == 'doctor';

  static String _shortCode(String uid) {
    final String clean = uid.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    return clean.length >= 6
        ? clean.substring(0, 6).toUpperCase()
        : clean.toUpperCase().padRight(6, '0');
  }

  static String generatePatientId(String uid) => 'MG-${_shortCode(uid)}';

  static String generateDoctorId(String uid) => 'DR-${_shortCode(uid)}';

  factory UserProfile.fromMap(String uid, Map<dynamic, dynamic>? map) {
    final String defaultPatientId = generatePatientId(uid);
    final String defaultDoctorId = generateDoctorId(uid);
    if (map == null) {
      return UserProfile(
        uid: uid,
        name: 'MediGlow User',
        email: '',
        role: 'patient',
        patientId: defaultPatientId,
        doctorId: defaultDoctorId,
        deviceId: AppConstants.defaultDeviceId,
        specialization: 'General Physician',
        age: '',
        phone: '',
        bloodGroup: '',
        medicalNotes: '',
        notificationsEnabled: true,
      );
    }
    return UserProfile(
      uid: uid,
      name: (map['name'] as String?) ?? 'MediGlow User',
      email: (map['email'] as String?) ?? '',
      role: (map['role'] as String?) ?? 'patient',
      patientId: (map['patientId'] as String?) ?? defaultPatientId,
      doctorId: (map['doctorId'] as String?) ?? defaultDoctorId,
      deviceId: (map['deviceId'] as String?) ?? AppConstants.defaultDeviceId,
      specialization:
          (map['specialization'] as String?) ?? 'General Physician',
      age: (map['age'] as String?) ?? '',
      phone: (map['phone'] as String?) ?? '',
      bloodGroup: (map['bloodGroup'] as String?) ?? '',
      medicalNotes: (map['medicalNotes'] as String?) ?? '',
      notificationsEnabled: map['notificationsEnabled'] is bool
          ? map['notificationsEnabled'] as bool
          : true,
    );
  }
}

/// Handles all Firebase Realtime Database CRUD operations for MediGlow.
class FirebaseService {
  FirebaseService({FirebaseDatabase? database}) : _customDb = database;

  final FirebaseDatabase? _customDb;

  FirebaseDatabase get _db =>
      _customDb ??
      FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: AppConstants.databaseUrl,
      );

  DatabaseReference _userRef(String uid) => _db.ref('users/$uid');
  DatabaseReference _patientIndexRef(String patientId) =>
      _db.ref('patientIndex/${patientId.trim().toUpperCase()}');
  DatabaseReference _doctorsRef() => _db.ref('doctors');
  DatabaseReference _prescriptionsRef(String patientId) =>
      _db.ref('prescriptions/${patientId.trim().toUpperCase()}');
  DatabaseReference _patientAppointmentsRef(String patientId) =>
      _db.ref('patientAppointments/${patientId.trim().toUpperCase()}');
  DatabaseReference _doctorAppointmentsRef(String doctorUid) =>
      _db.ref('doctorAppointments/$doctorUid');
  DatabaseReference _deviceRef([
    String deviceId = AppConstants.defaultDeviceId,
  ]) => _db.ref('devices/$deviceId');

  /// Initializes user profile, patient directory / doctor profile, and default device.
  Future<void> ensureUserAndDeviceInitialized({
    required String uid,
    required String email,
    String? name,
    String role = 'patient',
    String specialization = 'General Physician',
    String age = '',
    String phone = '',
    String bloodGroup = '',
    String medicalNotes = '',
    List<int> availableDays = const <int>[1, 2, 3, 4, 5],
    String deviceId = AppConstants.defaultDeviceId,
  }) async {
    final String displayName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : email.split('@').first;
    final String patientId = UserProfile.generatePatientId(uid);
    final String doctorId = UserProfile.generateDoctorId(uid);

    final DatabaseReference userRef = _userRef(uid);
    final DataSnapshot userSnap = await userRef.get();

    String effectiveRole = role;
    String effectivePatientId = patientId;
    String effectiveDoctorId = doctorId;
    String effectiveDeviceId = deviceId;

    if (!userSnap.exists) {
      await userRef.set(<String, dynamic>{
        'name': displayName,
        'email': email,
        'role': role,
        'patientId': patientId,
        'doctorId': doctorId,
        'deviceId': deviceId,
        'specialization': specialization,
        'age': age,
        'phone': phone,
        'bloodGroup': bloodGroup,
        'medicalNotes': medicalNotes,
        'notificationsEnabled': true,
        'createdAt': ServerValue.timestamp,
      });
    } else if (userSnap.value is Map) {
      final Map<dynamic, dynamic> existing = userSnap.value as Map;
      effectiveRole = (existing['role'] as String?) ?? 'patient';
      effectivePatientId =
          (existing['patientId'] as String?) ?? patientId;
      effectiveDoctorId =
          (existing['doctorId'] as String?) ?? doctorId;
      effectiveDeviceId =
          (existing['deviceId'] as String?) ?? deviceId;
      if (existing['patientId'] == null ||
          existing['doctorId'] == null ||
          existing['role'] == null) {
        await userRef.update(<String, dynamic>{
          'role': effectiveRole,
          'patientId': effectivePatientId,
          'doctorId': effectiveDoctorId,
          'deviceId': effectiveDeviceId,
        });
      }
    }

    if (effectiveRole == 'doctor') {
      final DatabaseReference docRef = _doctorsRef().child(uid);
      final DataSnapshot docSnap = await docRef.get();
      if (!docSnap.exists) {
        await docRef.set(<String, dynamic>{
          'uid': uid,
          'doctorId': effectiveDoctorId,
          'name': displayName,
          'email': email,
          'specialization': specialization,
          'clinicHours': '09:00 AM - 05:00 PM',
          'availableDays': availableDays,
        });
      }
      return;
    }

    // Patient directory index for Doctor lookup by Patient ID
    final DatabaseReference indexRef = _patientIndexRef(effectivePatientId);
    final DataSnapshot indexSnap = await indexRef.get();
    if (!indexSnap.exists) {
      await indexRef.set(
        PatientRecord(
          patientId: effectivePatientId,
          uid: uid,
          name: displayName,
          email: email,
          deviceId: effectiveDeviceId,
          age: age.isEmpty ? 'Not set' : age,
          phone: phone.isEmpty ? 'Not set' : phone,
          bloodGroup: bloodGroup.isEmpty ? 'Not set' : bloodGroup,
          medicalNotes: medicalNotes.isEmpty
              ? 'No medical notes added yet.'
              : medicalNotes,
        ).toMap(),
      );
    }

    final DatabaseReference devRef = _deviceRef(effectiveDeviceId);
    final DataSnapshot devSnap = await devRef.get();
    if (!devSnap.exists) {
      await devRef.set(<String, dynamic>{
        'ownerUid': uid,
        'deviceName': AppConstants.defaultDeviceName,
        'connection': <String, dynamic>{
          'online': false,
          'lastSeen': 0,
          'ipAddress': '',
        },
        'commands': <String, dynamic>{
          'active': false,
          'action': 'none',
          'compartment': 1,
          'reminderType': AppConstants.reminderBeforeBreakfast,
          'durationSeconds': 10,
          'commandId': '',
        },
        'status': <String, dynamic>{
          'activeCompartment': 0,
          'activeMedicineName': '',
          'activeReminderType': 'none',
          'alertActive': false,
          'lastUpdated': 0,
        },
      });
    }
  }

  Stream<UserProfile> watchUserProfile(String uid) {
    return _userRef(uid).onValue.map((DatabaseEvent event) {
      final Object? value = event.snapshot.value;
      return UserProfile.fromMap(uid, value is Map ? value : null);
    });
  }

  Future<void> updateUserPreferences({
    required String uid,
    String? name,
    bool? notificationsEnabled,
  }) async {
    final Map<String, dynamic> updates = <String, dynamic>{};
    if (name != null && name.trim().isNotEmpty) {
      updates['name'] = name.trim();
    }
    if (notificationsEnabled != null) {
      updates['notificationsEnabled'] = notificationsEnabled;
    }
    if (updates.isNotEmpty) {
      await _userRef(uid).update(updates);
    }
  }

  Future<void> updatePatientHealthInfo({
    required String uid,
    required String patientId,
    required String age,
    required String phone,
    required String bloodGroup,
    required String medicalNotes,
  }) async {
    final Map<String, dynamic> updates = <String, dynamic>{
      'age': age.trim(),
      'phone': phone.trim(),
      'bloodGroup': bloodGroup.trim(),
      'medicalNotes': medicalNotes.trim(),
    };
    await _userRef(uid).update(updates);
    await _patientIndexRef(patientId).update(<String, dynamic>{
      ...updates,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<PatientRecord?> lookupPatientById(String patientId) async {
    final String normalized = patientId.trim().toUpperCase();
    if (normalized.isEmpty) return null;
    final DataSnapshot snap = await _patientIndexRef(normalized).get();
    if (!snap.exists || snap.value is! Map) return null;
    return PatientRecord.fromMap(normalized, snap.value as Map);
  }

  Stream<List<DoctorProfile>> watchDoctors() {
    return _doctorsRef().onValue.map((DatabaseEvent event) {
      final Object? value = event.snapshot.value;
      if (value is! Map) return <DoctorProfile>[];
      final List<DoctorProfile> list = <DoctorProfile>[];
      value.forEach((dynamic key, dynamic item) {
        if (item is Map) {
          list.add(DoctorProfile.fromMap(key.toString(), item));
        }
      });
      list.sort((a, b) => a.name.compareTo(b.name));
      return list;
    });
  }

  Stream<DoctorProfile?> watchDoctor(String doctorUid) {
    return _doctorsRef().child(doctorUid).onValue.map((DatabaseEvent event) {
      final Object? value = event.snapshot.value;
      if (value is! Map) return null;
      return DoctorProfile.fromMap(doctorUid, value);
    });
  }

  Future<void> updateDoctorAvailability({
    required String doctorUid,
    required List<int> availableDays,
    required String clinicHours,
    String? specialization,
  }) async {
    final List<int> sorted = List<int>.from(availableDays)..sort();
    final Map<String, dynamic> updates = <String, dynamic>{
      'availableDays': sorted,
      'clinicHours': clinicHours.trim(),
    };
    if (specialization != null && specialization.trim().isNotEmpty) {
      updates['specialization'] = specialization.trim();
    }
    await _doctorsRef().child(doctorUid).update(updates);
  }

  Stream<List<PrescriptionRecord>> watchPrescriptions(String patientId) {
    return _prescriptionsRef(patientId)
        .orderByChild('prescribedAt')
        .onValue
        .map((DatabaseEvent event) {
          final Object? value = event.snapshot.value;
          if (value is! Map) return <PrescriptionRecord>[];
          final List<PrescriptionRecord> items = <PrescriptionRecord>[];
          value.forEach((dynamic key, dynamic item) {
            if (item is Map) {
              items.add(PrescriptionRecord.fromMap(key.toString(), item));
            }
          });
          items.sort((a, b) => b.prescribedAt.compareTo(a.prescribedAt));
          return items;
        });
  }

  Future<void> addPrescription({
    required String patientId,
    required String tabletName,
    required String dosage,
    required int compartment,
    required String doctorName,
    required String notes,
  }) async {
    final DatabaseReference ref = _prescriptionsRef(patientId).push();
    await ref.set(
      PrescriptionRecord(
        id: ref.key ?? '',
        tabletName: tabletName.trim(),
        dosage: dosage.trim(),
        compartment: compartment,
        doctorName: doctorName.trim(),
        notes: notes.trim(),
        prescribedAt: DateTime.now().millisecondsSinceEpoch,
      ).toMap(),
    );
  }

  Future<void> bookAppointment(AppointmentRecord appointment) async {
    final DatabaseReference patRef =
        _patientAppointmentsRef(appointment.patientId).push();
    final String apptId =
        patRef.key ?? 'appt_${DateTime.now().millisecondsSinceEpoch}';
    final Map<String, dynamic> data = appointment.toMap();
    await patRef.set(data);
    if (appointment.doctorUid.isNotEmpty) {
      await _doctorAppointmentsRef(appointment.doctorUid)
          .child(apptId)
          .set(data);
    }
  }

  Stream<List<AppointmentRecord>> watchPatientAppointments(String patientId) {
    return _patientAppointmentsRef(patientId).onValue.map((
      DatabaseEvent event,
    ) {
      final Object? value = event.snapshot.value;
      if (value is! Map) return <AppointmentRecord>[];
      final List<AppointmentRecord> items = <AppointmentRecord>[];
      value.forEach((dynamic key, dynamic item) {
        if (item is Map) {
          items.add(AppointmentRecord.fromMap(key.toString(), item));
        }
      });
      items.sort((a, b) => a.dateMillis.compareTo(b.dateMillis));
      return items;
    });
  }

  Stream<List<AppointmentRecord>> watchDoctorAppointments(String doctorUid) {
    return _doctorAppointmentsRef(doctorUid).onValue.map((
      DatabaseEvent event,
    ) {
      final Object? value = event.snapshot.value;
      if (value is! Map) return <AppointmentRecord>[];
      final List<AppointmentRecord> items = <AppointmentRecord>[];
      value.forEach((dynamic key, dynamic item) {
        if (item is Map) {
          items.add(AppointmentRecord.fromMap(key.toString(), item));
        }
      });
      items.sort((a, b) => a.dateMillis.compareTo(b.dateMillis));
      return items;
    });
  }

  Future<void> updateAppointmentStatus({
    required AppointmentRecord appointment,
    required String status,
    String doctorNote = '',
  }) async {
    final Map<String, dynamic> update = <String, dynamic>{
      'status': status,
      'doctorNote': doctorNote.trim(),
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
    await _patientAppointmentsRef(appointment.patientId)
        .child(appointment.id)
        .update(update);
    if (appointment.doctorUid.isNotEmpty) {
      await _doctorAppointmentsRef(appointment.doctorUid)
          .child(appointment.id)
          .update(update);
    }
  }

  Stream<MediGlowDevice> watchDevice([
    String deviceId = AppConstants.defaultDeviceId,
  ]) {
    return _deviceRef(deviceId).onValue.map((DatabaseEvent event) {
      final Object? value = event.snapshot.value;
      return MediGlowDevice.fromMap(deviceId, value is Map ? value : null);
    });
  }

  Stream<List<MedicineSchedule>> watchSchedules([
    String deviceId = AppConstants.defaultDeviceId,
  ]) {
    return _deviceRef(deviceId).child('schedule').onValue.map((
      DatabaseEvent event,
    ) {
      final Object? value = event.snapshot.value;
      if (value is! Map) return <MedicineSchedule>[];

      final List<MedicineSchedule> list = <MedicineSchedule>[];
      value.forEach((dynamic key, dynamic item) {
        if (item is Map) {
          list.add(MedicineSchedule.fromMap(key.toString(), item));
        }
      });

      list.sort((a, b) {
        final int compCmp = a.compartment.compareTo(b.compartment);
        if (compCmp != 0) return compCmp;
        return a.minutesFromMidnight.compareTo(b.minutesFromMidnight);
      });
      return list;
    });
  }

  Future<void> saveSchedule(
    MedicineSchedule schedule, {
    String deviceId = AppConstants.defaultDeviceId,
  }) async {
    await _deviceRef(deviceId)
        .child('schedule')
        .child(schedule.id)
        .set(schedule.toMap());
  }

  Future<void> setScheduleEnabled(
    String scheduleId,
    bool enabled, {
    String deviceId = AppConstants.defaultDeviceId,
  }) async {
    await _deviceRef(deviceId)
        .child('schedule')
        .child(scheduleId)
        .update(<String, dynamic>{'enabled': enabled});
  }

  Future<void> deleteSchedule(
    String scheduleId, {
    String deviceId = AppConstants.defaultDeviceId,
  }) async {
    await _deviceRef(deviceId).child('schedule').child(scheduleId).remove();
  }

  Stream<List<ReminderLog>> watchHistory([
    String deviceId = AppConstants.defaultDeviceId,
  ]) {
    return _deviceRef(deviceId)
        .child('history')
        .orderByChild('timestamp')
        .limitToLast(100)
        .onValue
        .map((DatabaseEvent event) {
          final Object? value = event.snapshot.value;
          if (value is! Map) return <ReminderLog>[];

          final List<ReminderLog> logs = <ReminderLog>[];
          value.forEach((dynamic key, dynamic item) {
            if (item is Map) {
              logs.add(ReminderLog.fromMap(key.toString(), item));
            }
          });
          logs.sort((a, b) => b.timestamp.compareTo(a.timestamp));
          return logs;
        });
  }

  Future<void> logReminderEvent({
    required String scheduleId,
    required String medicineName,
    required int compartment,
    required String reminderType,
    required String scheduledTime,
    required String status,
    String deviceId = AppConstants.defaultDeviceId,
  }) async {
    final DatabaseReference ref = _deviceRef(deviceId).child('history').push();
    await ref.set(<String, dynamic>{
      'scheduleId': scheduleId,
      'medicineName': medicineName,
      'compartment': compartment,
      'reminderType': reminderType,
      'scheduledTime': scheduledTime,
      'status': status,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Sends a stop command to the ESP32 and clears active alert flags.
  Future<void> sendStopCommand({
    required int compartment,
    String deviceId = AppConstants.defaultDeviceId,
  }) async {
    final String cmdId = 'stop_${DateTime.now().millisecondsSinceEpoch}';
    await _deviceRef(deviceId).child('commands').update(<String, dynamic>{
      'active': true,
      'action': 'stop',
      'compartment': compartment,
      'commandId': cmdId,
    });
  }

  /// Sends a remote test alert trigger command to the ESP32.
  Future<void> sendTriggerCommand({
    required int compartment,
    required String reminderType,
    int durationSeconds = 10,
    String deviceId = AppConstants.defaultDeviceId,
  }) async {
    final String cmdId = 'trig_${DateTime.now().millisecondsSinceEpoch}';
    await _deviceRef(deviceId).child('commands').set(<String, dynamic>{
      'active': true,
      'action': 'trigger',
      'compartment': compartment,
      'reminderType': reminderType,
      'durationSeconds': durationSeconds,
      'commandId': cmdId,
    });
  }
}
