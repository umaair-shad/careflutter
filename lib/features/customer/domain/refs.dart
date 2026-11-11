// Small nested value types shared across the customer entities (lightweight
// relation objects the backend embeds in larger responses).

/// A caregiver's service coverage (`serviceArea: { cities }`).
class ServiceArea {
  const ServiceArea({required this.cities});
  final List<String> cities;

  factory ServiceArea.fromJson(Map<String, dynamic> j) => ServiceArea(
        cities: ((j['cities'] as List?) ?? const [])
            .map((e) => e as String)
            .toList(growable: false),
      );
}

/// A user reference carrying just a display name (`user: { fullName }`).
class UserNameRef {
  const UserNameRef({required this.fullName});
  final String fullName;

  factory UserNameRef.fromJson(Map<String, dynamic> j) =>
      UserNameRef(fullName: j['fullName'] as String? ?? '');
}

/// The customer on a visit/booking (`customer: { id, phone, fullName }`).
class CustomerRef {
  const CustomerRef({
    required this.id,
    required this.phone,
    required this.fullName,
  });
  final String id;
  final String phone;
  final String fullName;

  factory CustomerRef.fromJson(Map<String, dynamic> j) => CustomerRef(
        id: j['id'] as String,
        phone: j['phone'] as String? ?? '',
        fullName: j['fullName'] as String? ?? '',
      );
}

/// A patient reference embedded on bookings/payments
/// (`patient: { id, name, relationship? }`). `relationship` is absent on the
/// payment include.
class PatientRef {
  const PatientRef({required this.id, required this.name, this.relationship});
  final String id;
  final String name;
  final String? relationship;

  factory PatientRef.fromJson(Map<String, dynamic> j) => PatientRef(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        relationship: j['relationship'] as String?,
      );
}

/// The caregiver reference on a booking detail
/// (`caregiver: { id, specialty, userId }`).
class CaregiverRef {
  const CaregiverRef({
    required this.id,
    required this.specialty,
    required this.userId,
  });
  final String id;
  final String specialty;
  final String userId;

  factory CaregiverRef.fromJson(Map<String, dynamic> j) => CaregiverRef(
        id: j['id'] as String,
        specialty: j['specialty'] as String,
        userId: j['userId'] as String,
      );
}

/// The payout request a settled payment's caregiver share belongs to
/// (`payoutRequest: { id, status }`).
class PayoutRequestRef {
  const PayoutRequestRef({required this.id, required this.status});
  final String id;
  final String status;

  factory PayoutRequestRef.fromJson(Map<String, dynamic> j) =>
      PayoutRequestRef(
        id: j['id'] as String,
        status: j['status'] as String,
      );
}

/// A recurring booking's rule (`recurrenceRule: { weekdays, startDate, endDate }`).
/// `weekdays`: 1 = Monday … 7 = Sunday (ISO).
class RecurrenceRule {
  const RecurrenceRule({
    required this.weekdays,
    required this.startDate,
    required this.endDate,
  });
  final List<int> weekdays;
  final String startDate;
  final String endDate;

  factory RecurrenceRule.fromJson(Map<String, dynamic> j) => RecurrenceRule(
        weekdays: ((j['weekdays'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(growable: false),
        startDate: j['startDate'] as String,
        endDate: j['endDate'] as String,
      );
}
