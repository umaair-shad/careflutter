import 'address.dart';
import 'customer_enums.dart';
import 'refs.dart';
import 'visit.dart';

/// A booking (`Booking` in caregiver.ts). Money fields are integer paisa.
class Booking {
  const Booking({
    required this.id,
    required this.customerId,
    required this.patientId,
    required this.caregiverId,
    required this.addressId,
    required this.type,
    this.recurrenceRule,
    required this.startDate,
    required this.endDate,
    required this.timeWindowStart,
    required this.timeWindowEnd,
    required this.serviceType,
    required this.rateSnapshot,
    this.promoCodeId,
    required this.discountAmount,
    required this.status,
    required this.respondBy,
    this.cancelledAt,
    this.cancelledById,
    this.cancelReason,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String customerId;
  final String patientId;
  final String caregiverId;
  final String addressId;
  final String type; // BookingType
  final RecurrenceRule? recurrenceRule;
  final String startDate;
  final String endDate;
  final String timeWindowStart;
  final String timeWindowEnd;
  final String serviceType; // Specialty
  final int rateSnapshot;
  final String? promoCodeId;
  final int discountAmount;
  final String status; // CaregiverBookingStatus
  final String respondBy;
  final String? cancelledAt;
  final String? cancelledById;
  final String? cancelReason;
  final String createdAt;
  final String updatedAt;

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: j['id'] as String,
        customerId: j['customerId'] as String? ?? '',
        patientId: j['patientId'] as String? ?? '',
        caregiverId: j['caregiverId'] as String? ?? '',
        addressId: j['addressId'] as String? ?? '',
        type: j['type'] as String? ?? 'SINGLE',
        recurrenceRule: j['recurrenceRule'] == null
            ? null
            : RecurrenceRule.fromJson(
                j['recurrenceRule'] as Map<String, dynamic>),
        startDate: j['startDate'] as String? ?? '',
        endDate: j['endDate'] as String? ?? '',
        timeWindowStart: j['timeWindowStart'] as String? ?? '',
        timeWindowEnd: j['timeWindowEnd'] as String? ?? '',
        serviceType: j['serviceType'] as String? ?? '',
        rateSnapshot: (j['rateSnapshot'] as num?)?.toInt() ?? 0,
        promoCodeId: j['promoCodeId'] as String?,
        discountAmount: (j['discountAmount'] as num?)?.toInt() ?? 0,
        status: j['status'] as String,
        respondBy: j['respondBy'] as String? ?? '',
        cancelledAt: j['cancelledAt'] as String?,
        cancelledById: j['cancelledById'] as String?,
        cancelReason: j['cancelReason'] as String?,
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}

/// A prescription file uploaded against a booking (`PrescriptionDocument`).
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
        bookingId: j['bookingId'] as String? ?? '',
        uploadedById: j['uploadedById'] as String? ?? '',
        fileKey: j['fileKey'] as String? ?? '',
        mimeType: j['mimeType'] as String? ?? '',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        createdAt: j['createdAt'] as String? ?? '',
      );
}

/// The subset of [PrescriptionDocument] returned on a booking detail
/// (`PrescriptionSummary`).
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
        mimeType: j['mimeType'] as String? ?? '',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        createdAt: j['createdAt'] as String? ?? '',
        uploadedById: j['uploadedById'] as String? ?? '',
      );
}

/// GET `/customer/bookings` item (`CustomerBookingListItem`): a [Booking] plus
/// its visits.
class CustomerBookingListItem {
  const CustomerBookingListItem({required this.booking, required this.visits});

  final Booking booking;
  final List<Visit> visits;

  factory CustomerBookingListItem.fromJson(Map<String, dynamic> j) =>
      CustomerBookingListItem(
        booking: Booking.fromJson(j),
        visits: ((j['visits'] as List?) ?? const [])
            .map((e) => Visit.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

/// POST `/customer/bookings` response and GET `/customer/bookings/:id`
/// (`BookingDetail`): a [Booking] with its visits, patient, address, caregiver
/// and prescription summaries.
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
  final CaregiverRef caregiver;
  final List<PrescriptionSummary> prescriptions;

  factory BookingDetail.fromJson(Map<String, dynamic> j) => BookingDetail(
        booking: Booking.fromJson(j),
        visits: ((j['visits'] as List?) ?? const [])
            .map((e) => Visit.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        patient: PatientRef.fromJson(j['patient'] as Map<String, dynamic>),
        address: Address.fromJson(j['address'] as Map<String, dynamic>),
        caregiver:
            CaregiverRef.fromJson(j['caregiver'] as Map<String, dynamic>),
        prescriptions: ((j['prescriptions'] as List?) ?? const [])
            .map((e) => PrescriptionSummary.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

/// POST `/customer/bookings` body (`CreateBookingInput`).
class CreateBookingInput {
  const CreateBookingInput({
    required this.patientId,
    required this.caregiverId,
    required this.addressId,
    this.type,
    this.isImmediate,
    required this.startDate,
    required this.endDate,
    required this.timeWindowStart,
    required this.timeWindowEnd,
    this.weekdays,
    this.offeredRate,
    this.promoCode,
    this.replaceExistingBookingId,
  });

  final String patientId;
  final String caregiverId;
  final String addressId;
  final BookingType? type;

  /// ASAP / emergency booking: skips schedule checks.
  final bool? isImmediate;

  /// YYYY-MM-DD.
  final String startDate;
  final String endDate;

  /// HH:mm.
  final String timeWindowStart;
  final String timeWindowEnd;

  /// Recurring only: 1 = Monday … 7 = Sunday.
  final List<int>? weekdays;

  /// Custom fee per visit in paisa, bounded by caregiver [minRatePerVisit, maxRatePerVisit].
  final int? offeredRate;
  final String? promoCode;
  final String? replaceExistingBookingId;

  Map<String, dynamic> toJson() => {
        'patientId': patientId,
        'caregiverId': caregiverId,
        'addressId': addressId,
        if (type != null) 'type': type!.wire,
        if (isImmediate != null) 'isImmediate': isImmediate,
        'startDate': startDate,
        'endDate': endDate,
        'timeWindowStart': timeWindowStart,
        'timeWindowEnd': timeWindowEnd,
        if (weekdays != null) 'weekdays': weekdays,
        if (offeredRate != null) 'offeredRate': offeredRate,
        if (promoCode != null) 'promoCode': promoCode,
        if (replaceExistingBookingId != null)
          'replaceExistingBookingId': replaceExistingBookingId,
      };
}

/// PATCH `/customer/bookings/:id/reschedule` body (`RescheduleInput`).
class RescheduleInput {
  const RescheduleInput({
    required this.visitId,
    required this.newDate,
    required this.timeWindowStart,
    required this.timeWindowEnd,
  });

  final String visitId;
  final String newDate;
  final String timeWindowStart;
  final String timeWindowEnd;

  Map<String, dynamic> toJson() => {
        'visitId': visitId,
        'newDate': newDate,
        'timeWindowStart': timeWindowStart,
        'timeWindowEnd': timeWindowEnd,
      };
}

/// GET `/customer/bookings/active-guard` response (`CustomerBookingGuard`).
class CustomerBookingGuard {
  const CustomerBookingGuard({
    this.blockedByLiveVisit = false,
    this.hasUnpaidPayment = false,
    this.unpaidVisitId,
    this.liveBookingId,
    this.liveVisitId,
    this.blockingBookingId,
    this.blockingCaregiverName,
    this.openCareRequestId,
  });

  final bool blockedByLiveVisit;
  final bool hasUnpaidPayment;
  final String? unpaidVisitId;
  final String? liveBookingId;
  final String? liveVisitId;
  final String? blockingBookingId;
  final String? blockingCaregiverName;
  final String? openCareRequestId;

  bool get isHardBlocked => blockedByLiveVisit || hasUnpaidPayment;

  factory CustomerBookingGuard.fromJson(Map<String, dynamic> j) {
    final bb = j['blockingBooking'] as Map<String, dynamic>?;
    final ocr = j['openCareRequest'] as Map<String, dynamic>?;
    return CustomerBookingGuard(
      blockedByLiveVisit: j['blockedByLiveVisit'] as bool? ?? false,
      hasUnpaidPayment: j['hasUnpaidPayment'] as bool? ?? false,
      unpaidVisitId: j['unpaidVisitId'] as String?,
      liveBookingId: j['liveBookingId'] as String?,
      liveVisitId: j['liveVisitId'] as String?,
      blockingBookingId: bb?['id'] as String?,
      blockingCaregiverName: bb?['caregiverName'] as String?,
      openCareRequestId: ocr?['id'] as String?,
    );
  }
}
