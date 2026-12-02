import 'package:flutter_test/flutter_test.dart';

import 'package:mediglow/models/doctor_model.dart';
import 'package:mediglow/models/medicine_model.dart';
import 'package:mediglow/services/firebase_service.dart';
import 'package:mediglow/utils/app_constants.dart';

void main() {
  test('Compartment 1 allows Before and After Breakfast only', () {
    expect(
      AppConstants.allowedReminderTypesForCompartment(1),
      equals(<String>[
        AppConstants.reminderBeforeBreakfast,
        AppConstants.reminderAfterBreakfast,
      ]),
    );
    expect(
      AppConstants.allowedReminderTypesForCompartment(2),
      equals(<String>[AppConstants.reminderNormal]),
    );
  });

  test('Conflict detection allows Before and After Breakfast at different times', () {
    const MedicineSchedule beforeBreakfast = MedicineSchedule(
      id: '1_before',
      medicineName: 'Thyroxine',
      compartment: 1,
      enabled: true,
      hour: 7,
      minute: 30,
      reminderType: AppConstants.reminderBeforeBreakfast,
      durationSeconds: 15,
      days: <int>[1, 2, 3, 4, 5, 6, 7],
    );

    const MedicineSchedule afterBreakfast = MedicineSchedule(
      id: '1_after',
      medicineName: 'Vitamin D',
      compartment: 1,
      enabled: true,
      hour: 8,
      minute: 30,
      reminderType: AppConstants.reminderAfterBreakfast,
      durationSeconds: 15,
      days: <int>[1, 2, 3, 4, 5, 6, 7],
    );

    const MedicineSchedule overlappingSameTime = MedicineSchedule(
      id: '1_dup',
      medicineName: 'Duplicate',
      compartment: 1,
      enabled: true,
      hour: 7,
      minute: 30,
      reminderType: AppConstants.reminderAfterBreakfast,
      durationSeconds: 15,
      days: <int>[1, 2, 3],
    );

    expect(beforeBreakfast.conflictsWith(afterBreakfast), isFalse);
    expect(beforeBreakfast.conflictsWith(overlappingSameTime), isTrue);
  });

  test('Patient ID generation and Doctor model parsing work', () {
    expect(UserProfile.generatePatientId('ab12cd34ef'), equals('MG-AB12CD'));

    final DoctorProfile doc = DoctorProfile.fromMap('doc1', <String, dynamic>{
      'name': 'Dr. Rao',
      'specialization': 'Cardiology',
      'availableDays': <int>[1, 3, 5],
    });
    expect(doc.availableDaysSummary, equals('Mon, Wed, Fri'));
  });
}
