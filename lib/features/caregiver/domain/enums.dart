/// Enum types for the caregiver data layer, mirroring the string-union types in
/// `carenative/src/api/types/core.ts` and `caregiver.ts`. Each enum carries its
/// backend wire value (SCREAMING_SNAKE, as the API sends it) and parses from it.
///
/// `fromWire` throws [ArgumentError] on an unrecognised value so a contract drift
/// surfaces loudly rather than being silently swallowed.
library;

enum UserRole {
  customer('CUSTOMER'),
  caregiver('CAREGIVER'),
  admin('ADMIN');

  const UserRole(this.wire);
  final String wire;

  static UserRole fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown UserRole: $v'),
      );
}

enum UserStatus {
  active('ACTIVE'),
  suspended('SUSPENDED'),
  deactivated('DEACTIVATED');

  const UserStatus(this.wire);
  final String wire;

  static UserStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown UserStatus: $v'),
      );
}

enum Specialty {
  nursing('NURSING'),
  physiotherapy('PHYSIOTHERAPY'),
  postSurgeryCare('POST_SURGERY_CARE'),
  elderlyCare('ELDERLY_CARE'),
  doctor('DOCTOR');

  const Specialty(this.wire);
  final String wire;

  static Specialty fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown Specialty: $v'),
      );
}

enum LicenseBody {
  pnc('PNC'),
  pmdc('PMDC'),
  other('OTHER');

  const LicenseBody(this.wire);
  final String wire;

  static LicenseBody fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown LicenseBody: $v'),
      );
}

enum VerificationStatus {
  pending('PENDING'),
  approved('APPROVED'),
  rejected('REJECTED'),
  suspended('SUSPENDED');

  const VerificationStatus(this.wire);
  final String wire;

  static VerificationStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown VerificationStatus: $v'),
      );
}

enum CaregiverBadge {
  bronze('BRONZE'),
  silver('SILVER'),
  gold('GOLD'),
  platinum('PLATINUM');

  const CaregiverBadge(this.wire);
  final String wire;

  static CaregiverBadge fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown CaregiverBadge: $v'),
      );
}

enum DocType {
  license('LICENSE'),
  certificate('CERTIFICATE'),
  cnicCopy('CNIC_COPY'),
  other('OTHER');

  const DocType(this.wire);
  final String wire;

  static DocType fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown DocType: $v'),
      );
}

/// Visit lifecycle. REQUESTED → CONFIRMED → EN_ROUTE → CHECKED_IN → IN_PROGRESS
/// → CHECKED_OUT → COMPLETED (or DECLINED / CANCELLED).
enum VisitStatus {
  requested('REQUESTED'),
  confirmed('CONFIRMED'),
  declined('DECLINED'),
  cancelled('CANCELLED'),
  enRoute('EN_ROUTE'),
  checkedIn('CHECKED_IN'),
  inProgress('IN_PROGRESS'),
  checkedOut('CHECKED_OUT'),
  completed('COMPLETED');

  const VisitStatus(this.wire);
  final String wire;

  static VisitStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown VisitStatus: $v'),
      );
}

enum CaregiverBookingStatus {
  requested('REQUESTED'),
  confirmed('CONFIRMED'),
  declined('DECLINED'),
  cancelled('CANCELLED'),
  completed('COMPLETED');

  const CaregiverBookingStatus(this.wire);
  final String wire;

  static CaregiverBookingStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown CaregiverBookingStatus: $v'),
      );
}

enum BookingType {
  single('SINGLE'),
  recurring('RECURRING');

  const BookingType(this.wire);
  final String wire;

  static BookingType fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown BookingType: $v'),
      );
}

enum PatientRelation {
  self('SELF'),
  familyMember('FAMILY_MEMBER');

  const PatientRelation(this.wire);
  final String wire;

  static PatientRelation fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown PatientRelation: $v'),
      );
}

enum CheckMethod {
  gps('GPS'),
  otp('OTP');

  const CheckMethod(this.wire);
  final String wire;

  static CheckMethod fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown CheckMethod: $v'),
      );
}

enum PaymentMethod {
  cash('CASH'),
  card('CARD'),
  jazzcash('JAZZCASH'),
  easypaisa('EASYPAISA');

  const PaymentMethod(this.wire);
  final String wire;

  static PaymentMethod fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown PaymentMethod: $v'),
      );
}

enum PaymentStatus {
  pending('PENDING'),
  paid('PAID'),
  failed('FAILED'),
  refunded('REFUNDED');

  const PaymentStatus(this.wire);
  final String wire;

  static PaymentStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown PaymentStatus: $v'),
      );
}

/// TRANSFERRED: the admin sent the money; PAID once the caregiver confirms it.
enum PayoutStatus {
  requested('REQUESTED'),
  processing('PROCESSING'),
  transferred('TRANSFERRED'),
  paid('PAID'),
  rejected('REJECTED');

  const PayoutStatus(this.wire);
  final String wire;

  static PayoutStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown PayoutStatus: $v'),
      );
}

enum PayoutAccountType {
  bank('BANK'),
  mobileWallet('MOBILE_WALLET');

  const PayoutAccountType(this.wire);
  final String wire;

  static PayoutAccountType fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown PayoutAccountType: $v'),
      );
}

enum IncidentSource {
  customerComplaint('CUSTOMER_COMPLAINT'),
  caregiverReport('CAREGIVER_REPORT'),
  sos('SOS');

  const IncidentSource(this.wire);
  final String wire;

  static IncidentSource fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown IncidentSource: $v'),
      );
}

enum IncidentPriority {
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH'),
  critical('CRITICAL');

  const IncidentPriority(this.wire);
  final String wire;

  static IncidentPriority fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown IncidentPriority: $v'),
      );
}

enum IncidentStatus {
  open('OPEN'),
  inReview('IN_REVIEW'),
  resolved('RESOLVED');

  const IncidentStatus(this.wire);
  final String wire;

  static IncidentStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown IncidentStatus: $v'),
      );
}

enum DisputeStatus {
  open('OPEN'),
  resolved('RESOLVED');

  const DisputeStatus(this.wire);
  final String wire;

  static DisputeStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown DisputeStatus: $v'),
      );
}

enum NotificationChannel {
  sms('SMS'),
  whatsapp('WHATSAPP'),
  push('PUSH'),
  email('EMAIL');

  const NotificationChannel(this.wire);
  final String wire;

  static NotificationChannel fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown NotificationChannel: $v'),
      );
}

enum NotificationStatus {
  queued('QUEUED'),
  sent('SENT'),
  failed('FAILED');

  const NotificationStatus(this.wire);
  final String wire;

  static NotificationStatus fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown NotificationStatus: $v'),
      );
}

enum Language {
  en('EN'),
  ur('UR');

  const Language(this.wire);
  final String wire;

  static Language fromWire(String v) => values.firstWhere(
        (e) => e.wire == v,
        orElse: () => throw ArgumentError('Unknown Language: $v'),
      );
}
