/// Enumerated value types the customer surface accepts on requests and query
/// strings, ported from `carenative/src/api/types/core.ts` and `caregiver.ts`.
///
/// Each constant carries its backend wire value (SCREAMING_SNAKE_CASE). Response
/// models keep these fields as raw [String] (matching the auth `Me` port) so an
/// unexpected backend value is never lost or crashes parsing; these enums are
/// for building requests where the caller picks a known value.
library;

/// Caregiver specialty (`Specialty`).
enum Specialty {
  nursing('NURSING'),
  physiotherapy('PHYSIOTHERAPY'),
  postSurgeryCare('POST_SURGERY_CARE'),
  elderlyCare('ELDERLY_CARE'),
  doctor('DOCTOR');

  const Specialty(this.wire);
  final String wire;

  static Specialty? from(String? v) => _lookup(values, v, (e) => e.wire);
}

/// Payment method (`PaymentMethod`). CARD opens Stripe Checkout.
enum PaymentMethod {
  cash('CASH'),
  card('CARD'),
  jazzcash('JAZZCASH'),
  easypaisa('EASYPAISA');

  const PaymentMethod(this.wire);
  final String wire;

  static PaymentMethod? from(String? v) => _lookup(values, v, (e) => e.wire);
}

/// Payment status (`PaymentStatus`).
enum PaymentStatus {
  pending('PENDING'),
  paid('PAID'),
  failed('FAILED'),
  refunded('REFUNDED');

  const PaymentStatus(this.wire);
  final String wire;

  static PaymentStatus? from(String? v) => _lookup(values, v, (e) => e.wire);
}

/// Booking status as seen by the customer (`CaregiverBookingStatus`).
enum BookingStatus {
  requested('REQUESTED'),
  confirmed('CONFIRMED'),
  declined('DECLINED'),
  cancelled('CANCELLED'),
  completed('COMPLETED');

  const BookingStatus(this.wire);
  final String wire;

  static BookingStatus? from(String? v) => _lookup(values, v, (e) => e.wire);
}

/// Booking type (`BookingType`).
enum BookingType {
  single('SINGLE'),
  recurring('RECURRING');

  const BookingType(this.wire);
  final String wire;

  static BookingType? from(String? v) => _lookup(values, v, (e) => e.wire);
}

/// Who the patient is to the customer (`PatientRelation`).
enum PatientRelation {
  self('SELF'),
  familyMember('FAMILY_MEMBER');

  const PatientRelation(this.wire);
  final String wire;

  static PatientRelation? from(String? v) => _lookup(values, v, (e) => e.wire);
}

/// Safety-incident priority (`IncidentPriority`).
enum IncidentPriority {
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH'),
  critical('CRITICAL');

  const IncidentPriority(this.wire);
  final String wire;

  static IncidentPriority? from(String? v) => _lookup(values, v, (e) => e.wire);
}

T? _lookup<T>(List<T> values, String? v, String Function(T) wire) {
  if (v == null) return null;
  for (final e in values) {
    if (wire(e) == v) return e;
  }
  return null;
}
