import 'enums.dart';
import 'visit.dart';

/// A saved address (`Address` in caregiver.ts). Lat/lng are Decimal strings.
class Address {
  const Address({
    required this.id,
    required this.userId,
    required this.label,
    required this.addressLine,
    required this.city,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;
  final String? label;
  final String addressLine;
  final String city;
  final String latitude;
  final String longitude;
  final String createdAt;
  final String updatedAt;

  factory Address.fromJson(Map<String, dynamic> j) => Address(
        id: j['id'] as String,
        userId: j['userId'] as String,
        label: j['label'] as String?,
        addressLine: j['addressLine'] as String,
        city: j['city'] as String,
        latitude: j['latitude'].toString(),
        longitude: j['longitude'].toString(),
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}

/// Full patient record, decrypted for the assigned caregiver (`PatientProfile`).
class PatientProfile {
  const PatientProfile({
    required this.id,
    required this.ownerUserId,
    required this.name,
    required this.relationship,
    required this.dateOfBirth,
    required this.gender,
    required this.medicalContext,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerUserId;
  final String name;
  final PatientRelation relationship;
  final String? dateOfBirth;
  final String? gender;

  /// Decrypted for the assigned caregiver.
  final String? medicalContext;
  final String createdAt;
  final String updatedAt;

  factory PatientProfile.fromJson(Map<String, dynamic> j) => PatientProfile(
        id: j['id'] as String,
        ownerUserId: j['ownerUserId'] as String,
        name: j['name'] as String,
        relationship: PatientRelation.fromWire(j['relationship'] as String),
        dateOfBirth: j['dateOfBirth'] as String?,
        gender: j['gender'] as String?,
        medicalContext: j['medicalContext'] as String?,
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}

/// A lightweight patient reference carried on list/detail payloads.
class PatientRef {
  const PatientRef({
    required this.id,
    required this.name,
    required this.relationship,
  });

  /// Nullable on [CaregiverVisitListItem] where only `name` + `relationship` ship.
  final String? id;
  final String name;
  final PatientRelation relationship;

  factory PatientRef.fromJson(Map<String, dynamic> j) => PatientRef(
        id: j['id'] as String?,
        name: j['name'] as String,
        relationship: PatientRelation.fromWire(j['relationship'] as String),
      );
}

/// Recurring-booking rule. `weekdays` are ISO (1 = Monday … 7 = Sunday) — note
/// this differs from availability's 0-based day-of-week.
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
        weekdays:
            (j['weekdays'] as List<dynamic>).map((e) => e as int).toList(),
        startDate: j['startDate'] as String,
        endDate: j['endDate'] as String,
      );
}

/// A booking (`Booking` in caregiver.ts). Money fields are integer paisa.
class Booking {
  const Booking({
    required this.id,
    required this.customerId,
    required this.patientId,
    required this.caregiverId,
    required this.addressId,
    required this.type,
    required this.recurrenceRule,
    required this.startDate,
    required this.endDate,
    required this.timeWindowStart,
    required this.timeWindowEnd,
    required this.serviceType,
    required this.rateSnapshot,
    required this.promoCodeId,
    required this.discountAmount,
    required this.status,
    required this.respondBy,
    required this.cancelledAt,
    required this.cancelledById,
    required this.cancelReason,
    required this.createdAt,
    required this.updatedAt,
    this.isImmediate = false,
  });

  final String id;
  final String customerId;
  final String patientId;
  final String caregiverId;
  final String addressId;
  final BookingType type;
  final RecurrenceRule? recurrenceRule;
  final String startDate;
  final String endDate;
  final String timeWindowStart;
  final String timeWindowEnd;
  final Specialty serviceType;
  final int rateSnapshot;
  final String? promoCodeId;
  final int discountAmount;
  final CaregiverBookingStatus status;

  /// createdAt + response window; informational, not enforced by the API.
  final String respondBy;
  final String? cancelledAt;
  final String? cancelledById;
  final String? cancelReason;
  final String createdAt;
  final String updatedAt;
  final bool isImmediate;

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: j['id'] as String,
        customerId: j['customerId'] as String,
        patientId: j['patientId'] as String,
        caregiverId: j['caregiverId'] as String,
        addressId: j['addressId'] as String,
        type: BookingType.fromWire(j['type'] as String),
        recurrenceRule: j['recurrenceRule'] == null
            ? null
            : RecurrenceRule.fromJson(
                j['recurrenceRule'] as Map<String, dynamic>),
        startDate: j['startDate'] as String,
        endDate: j['endDate'] as String,
        timeWindowStart: j['timeWindowStart'] as String,
        timeWindowEnd: j['timeWindowEnd'] as String,
        serviceType: Specialty.fromWire(j['serviceType'] as String),
        rateSnapshot: j['rateSnapshot'] as int,
        promoCodeId: j['promoCodeId'] as String?,
        discountAmount: j['discountAmount'] as int? ?? 0,
        status: CaregiverBookingStatus.fromWire(j['status'] as String),
        respondBy: j['respondBy'] as String,
        cancelledAt: j['cancelledAt'] as String?,
        cancelledById: j['cancelledById'] as String?,
        cancelReason: j['cancelReason'] as String?,
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
        isImmediate: j['isImmediate'] as bool? ?? false,
      );
}

/// Full uploaded prescription record (`PrescriptionDocument`).
class PrescriptionDocument {
  const PrescriptionDocument({
    required this.id,
    required this.bookingId,
    required this.uploadedById,
    required this.fileKey,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAt,
  });

  final String id;
  final String bookingId;
  final String uploadedById;
  final String fileKey;
  final String mimeType;
  final int sizeBytes;
  final String createdAt;

  factory PrescriptionDocument.fromJson(Map<String, dynamic> j) =>
      PrescriptionDocument(
        id: j['id'] as String,
        bookingId: j['bookingId'] as String,
        uploadedById: j['uploadedById'] as String,
        fileKey: j['fileKey'] as String,
        mimeType: j['mimeType'] as String,
        sizeBytes: j['sizeBytes'] as int,
        createdAt: j['createdAt'] as String,
      );
}

/// Prescription metadata without the file key (`PrescriptionSummary`).
class PrescriptionSummary {
  const PrescriptionSummary({
    required this.id,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAt,
    required this.uploadedById,
  });

  final String id;
  final String mimeType;
  final int sizeBytes;
  final String createdAt;
  final String uploadedById;

  factory PrescriptionSummary.fromJson(Map<String, dynamic> j) =>
      PrescriptionSummary(
        id: j['id'] as String,
        mimeType: j['mimeType'] as String,
        sizeBytes: j['sizeBytes'] as int,
        createdAt: j['createdAt'] as String,
        uploadedById: j['uploadedById'] as String,
      );
}

/// Caregiver-visible caregiver summary carried on [BookingDetail].
class BookingCaregiverRef {
  const BookingCaregiverRef({
    required this.id,
    required this.specialty,
    required this.userId,
  });

  final String id;
  final Specialty specialty;
  final String userId;

  factory BookingCaregiverRef.fromJson(Map<String, dynamic> j) =>
      BookingCaregiverRef(
        id: j['id'] as String,
        specialty: Specialty.fromWire(j['specialty'] as String),
        userId: j['userId'] as String,
      );
}

/// GET /caregiver/bookings item (`CaregiverBookingListItem`).
class CaregiverBookingListItem {
  const CaregiverBookingListItem({
    required this.booking,
    required this.patient,
    required this.address,
    required this.visits,
  });

  final Booking booking;
  final PatientRef patient;
  final Address address;
  final List<Visit> visits;

  factory CaregiverBookingListItem.fromJson(Map<String, dynamic> j) =>
      CaregiverBookingListItem(
        booking: Booking.fromJson(j),
        patient: PatientRef.fromJson(j['patient'] as Map<String, dynamic>),
        address: Address.fromJson(j['address'] as Map<String, dynamic>),
        visits: ((j['visits'] as List<dynamic>?) ?? const [])
            .map((e) => Visit.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// accept / decline response (`BookingDetail`).
class BookingDetail {
  const BookingDetail({
    required this.booking,
    required this.visits,
    required this.patient,
    required this.address,
    required this.caregiver,
    required this.prescriptions,
  });

  final Booking booking;
  final List<Visit> visits;
  final PatientRef patient;
  final Address address;
  final BookingCaregiverRef caregiver;
  final List<PrescriptionSummary> prescriptions;

  factory BookingDetail.fromJson(Map<String, dynamic> j) => BookingDetail(
        booking: Booking.fromJson(j),
        visits: ((j['visits'] as List<dynamic>?) ?? const [])
            .map((e) => Visit.fromJson(e as Map<String, dynamic>))
            .toList(),
        patient: PatientRef.fromJson(j['patient'] as Map<String, dynamic>),
        address: Address.fromJson(j['address'] as Map<String, dynamic>),
        caregiver: BookingCaregiverRef.fromJson(
            j['caregiver'] as Map<String, dynamic>),
        prescriptions: ((j['prescriptions'] as List<dynamic>?) ?? const [])
            .map((e) => PrescriptionSummary.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
