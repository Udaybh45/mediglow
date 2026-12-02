import '../utils/app_constants.dart';

/// Patient summary stored under `/patientIndex/{patientId}` for quick doctor lookup.
class PatientRecord {
  const PatientRecord({
    required this.patientId,
    required this.uid,
    required this.name,
    required this.email,
    required this.deviceId,
    required this.age,
    required this.phone,
    required this.bloodGroup,
    required this.medicalNotes,
  });

  final String patientId;
  final String uid;
  final String name;
  final String email;
  final String deviceId;
  final String age;
  final String phone;
  final String bloodGroup;
  final String medicalNotes;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'uid': uid,
      'name': name,
      'email': email,
      'deviceId': deviceId,
      'age': age,
      'phone': phone,
      'bloodGroup': bloodGroup,
      'medicalNotes': medicalNotes,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
  }

  factory PatientRecord.fromMap(String patientId, Map<dynamic, dynamic> map) {
    return PatientRecord(
      patientId: patientId,
      uid: (map['uid'] as String?) ?? '',
      name: (map['name'] as String?) ?? 'Patient',
      email: (map['email'] as String?) ?? '',
      deviceId: (map['deviceId'] as String?) ?? AppConstants.defaultDeviceId,
      age: (map['age'] as String?) ?? 'Not set',
      phone: (map['phone'] as String?) ?? 'Not set',
      bloodGroup: (map['bloodGroup'] as String?) ?? 'Not set',
      medicalNotes:
          (map['medicalNotes'] as String?) ?? 'No medical notes added yet.',
    );
  }
}

/// Doctor profile & appointment-day availability stored under `/doctors/{doctorUid}`.
class DoctorProfile {
  const DoctorProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.specialization,
    required this.clinicHours,
    required this.availableDays,
  });

  final String uid;
  final String name;
  final String email;
  final String specialization;
  final String clinicHours;
  final List<int> availableDays; // 1=Mon .. 7=Sun

  String get availableDaysSummary => AppConstants.formatDays(availableDays);

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'uid': uid,
      'name': name,
      'email': email,
      'specialization': specialization,
      'clinicHours': clinicHours,
      'availableDays': availableDays,
    };
  }

  factory DoctorProfile.fromMap(String uid, Map<dynamic, dynamic> map) {
    final List<int> days = <int>[];
    final dynamic rawDays = map['availableDays'];
    if (rawDays is List) {
      for (final dynamic item in rawDays) {
        if (item is num && item.toInt() >= 1 && item.toInt() <= 7) {
          days.add(item.toInt());
        }
      }
    }
    if (days.isEmpty) {
      days.addAll(const <int>[1, 2, 3, 4, 5]);
    }

    return DoctorProfile(
      uid: uid,
      name: (map['name'] as String?) ?? 'Doctor',
      email: (map['email'] as String?) ?? '',
      specialization:
          (map['specialization'] as String?) ?? 'General Physician',
      clinicHours: (map['clinicHours'] as String?) ?? '09:00 AM - 05:00 PM',
      availableDays: days,
    );
  }
}

/// Previous prescription record stored under `/prescriptions/{patientId}/{id}`.
class PrescriptionRecord {
  const PrescriptionRecord({
    required this.id,
    required this.tabletName,
    required this.dosage,
    required this.compartment,
    required this.doctorName,
    required this.notes,
    required this.prescribedAt,
  });

  final String id;
  final String tabletName;
  final String dosage;
  final int compartment;
  final String doctorName;
  final String notes;
  final int prescribedAt;

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(prescribedAt);

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'tabletName': tabletName,
      'dosage': dosage,
      'compartment': compartment,
      'doctorName': doctorName,
      'notes': notes,
      'prescribedAt': prescribedAt,
    };
  }

  factory PrescriptionRecord.fromMap(String id, Map<dynamic, dynamic> map) {
    return PrescriptionRecord(
      id: id,
      tabletName: (map['tabletName'] as String?) ?? 'Medicine',
      dosage: (map['dosage'] as String?) ?? '',
      compartment: (map['compartment'] as num?)?.toInt() ?? 1,
      doctorName: (map['doctorName'] as String?) ?? 'Doctor',
      notes: (map['notes'] as String?) ?? '',
      prescribedAt: (map['prescribedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Doctor appointment stored under `/patientAppointments/{patientId}/{id}`
/// and `/doctorAppointments/{doctorUid}/{id}`.
class AppointmentRecord {
  const AppointmentRecord({
    required this.id,
    required this.patientId,
    required this.patientUid,
    required this.patientName,
    required this.doctorUid,
    required this.doctorName,
    required this.specialization,
    required this.dateMillis,
    required this.weekday,
    required this.timeSlot,
    required this.reason,
    required this.status,
    required this.createdBy,
    required this.createdAt,
    this.doctorNote = '',
    this.updatedAt = 0,
  });

  final String id;
  final String patientId;
  final String patientUid;
  final String patientName;
  final String doctorUid;
  final String doctorName;
  final String specialization;
  final int dateMillis;
  final int weekday; // 1=Mon .. 7=Sun
  final String timeSlot;
  final String reason;
  final String status; // pending, confirmed, completed, cancelled
  final String createdBy; // patient, doctor
  final int createdAt;
  final String doctorNote;
  final int updatedAt;

  DateTime get appointmentDate =>
      DateTime.fromMillisecondsSinceEpoch(dateMillis);

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'patientId': patientId,
      'patientUid': patientUid,
      'patientName': patientName,
      'doctorUid': doctorUid,
      'doctorName': doctorName,
      'specialization': specialization,
      'dateMillis': dateMillis,
      'weekday': weekday,
      'timeSlot': timeSlot,
      'reason': reason,
      'status': status,
      'createdBy': createdBy,
      'createdAt': createdAt,
      'doctorNote': doctorNote,
      'updatedAt': updatedAt,
    };
  }

  factory AppointmentRecord.fromMap(String id, Map<dynamic, dynamic> map) {
    final int millis = (map['dateMillis'] as num?)?.toInt() ?? 0;
    final DateTime dt = DateTime.fromMillisecondsSinceEpoch(millis);
    return AppointmentRecord(
      id: id,
      patientId: (map['patientId'] as String?) ?? '',
      patientUid: (map['patientUid'] as String?) ?? '',
      patientName: (map['patientName'] as String?) ?? 'Patient',
      doctorUid: (map['doctorUid'] as String?) ?? '',
      doctorName: (map['doctorName'] as String?) ?? 'Doctor',
      specialization:
          (map['specialization'] as String?) ?? 'General Physician',
      dateMillis: millis,
      weekday: (map['weekday'] as num?)?.toInt() ?? dt.weekday,
      timeSlot: (map['timeSlot'] as String?) ?? '10:00 AM',
      reason: (map['reason'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'pending',
      createdBy: (map['createdBy'] as String?) ?? 'patient',
      createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
      doctorNote: (map['doctorNote'] as String?) ?? '',
      updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}
