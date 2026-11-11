import 'address.dart';
import 'booking.dart';
import 'patient.dart';
import 'refs.dart';
import 'review.dart';

/// A single scheduled visit under a booking (`Visit` in caregiver.ts).
class Visit {
  const Visit({
    required this.id,
    required this.bookingId,
    required this.scheduledDate,
    required this.timeWindowStart,
    required this.timeWindowEnd,
    required this.status,
    this.enRouteAt,
    this.checkInAt,
    this.checkOutAt,
    this.checkInMethod,
    this.checkOutMethod,
    this.checkInLat,
    this.checkInLng,
    this.checkOutLat,
    this.checkOutLng,
    this.rescheduledFromId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String bookingId;
  final String scheduledDate;
  final String timeWindowStart;
  final String timeWindowEnd;
  final String status; // VisitStatus
  final String? enRouteAt;
  final String? checkInAt;
  final String? checkOutAt;
  final String? checkInMethod; // 'GPS' | 'OTP'
  final String? checkOutMethod;
  final String? checkInLat;
  final String? checkInLng;
  final String? checkOutLat;
  final String? checkOutLng;
  final String? rescheduledFromId;
  final String createdAt;
  final String updatedAt;

  factory Visit.fromJson(Map<String, dynamic> j) => Visit(
        id: j['id'] as String,
        bookingId: j['bookingId'] as String? ?? '',
        scheduledDate: j['scheduledDate'] as String? ?? '',
        timeWindowStart: j['timeWindowStart'] as String? ?? '',
        timeWindowEnd: j['timeWindowEnd'] as String? ?? '',
        status: j['status'] as String,
        enRouteAt: j['enRouteAt'] as String?,
        checkInAt: j['checkInAt'] as String?,
        checkOutAt: j['checkOutAt'] as String?,
        checkInMethod: j['checkInMethod'] as String?,
        checkOutMethod: j['checkOutMethod'] as String?,
        checkInLat: j['checkInLat'] as String?,
        checkInLng: j['checkInLng'] as String?,
        checkOutLat: j['checkOutLat'] as String?,
        checkOutLng: j['checkOutLng'] as String?,
        rescheduledFromId: j['rescheduledFromId'] as String?,
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}

/// One row of a visit's status transitions (`VisitStatusHistory`).
class VisitStatusHistory {
  const VisitStatusHistory({
    required this.id,
    required this.visitId,
    this.fromStatus,
    required this.toStatus,
    this.actorId,
    required this.at,
  });

  final String id;
  final String visitId;
  final String? fromStatus;
  final String toStatus;
  final String? actorId;
  final String at;

  factory VisitStatusHistory.fromJson(Map<String, dynamic> j) =>
      VisitStatusHistory(
        id: j['id'] as String,
        visitId: j['visitId'] as String? ?? '',
        fromStatus: j['fromStatus'] as String?,
        toStatus: j['toStatus'] as String,
        actorId: j['actorId'] as String?,
        at: j['at'] as String? ?? '',
      );
}

/// The caregiver's post-visit note (`VisitNote`).
class VisitNote {
  const VisitNote({
    required this.id,
    required this.visitId,
    required this.caregiverId,
    required this.summary,
    required this.submittedAt,
  });

  final String id;
  final String visitId;
  final String caregiverId;
  final String summary;
  final String submittedAt;

  factory VisitNote.fromJson(Map<String, dynamic> j) => VisitNote(
        id: j['id'] as String,
        visitId: j['visitId'] as String? ?? '',
        caregiverId: j['caregiverId'] as String? ?? '',
        summary: j['summary'] as String? ?? '',
        submittedAt: j['submittedAt'] as String? ?? '',
      );
}

/// A payment summary embedded on a visit detail (`VisitPaymentSummary`), so the
/// customer can confirm cash by id.
class VisitPaymentSummary {
  const VisitPaymentSummary({
    required this.id,
    required this.method,
    required this.status,
    required this.amount,
    required this.caregiverAmount,
    this.paidAt,
    this.customerConfirmedAt,
    this.caregiverConfirmedAt,
  });

  final String id;
  final String method; // PaymentMethod
  final String status; // PaymentStatus
  final int amount;
  final int caregiverAmount;
  final String? paidAt;
  final String? customerConfirmedAt;
  final String? caregiverConfirmedAt;

  factory VisitPaymentSummary.fromJson(Map<String, dynamic> j) =>
      VisitPaymentSummary(
        id: j['id'] as String,
        method: j['method'] as String,
        status: j['status'] as String,
        amount: (j['amount'] as num).toInt(),
        caregiverAmount: (j['caregiverAmount'] as num).toInt(),
        paidAt: j['paidAt'] as String?,
        customerConfirmedAt: j['customerConfirmedAt'] as String?,
        caregiverConfirmedAt: j['caregiverConfirmedAt'] as String?,
      );
}

/// The booking embedded on a [CustomerVisitDetail]: a [Booking] plus the full
/// patient, address, prescriptions and customer identity.
class VisitDetailBooking {
  const VisitDetailBooking({
    required this.booking,
    required this.patient,
    required this.address,
    required this.prescriptions,
    required this.customer,
  });

  final Booking booking;
  final PatientProfile patient;
  final Address address;
  final List<PrescriptionDocument> prescriptions;
  final CustomerRef customer;

  factory VisitDetailBooking.fromJson(Map<String, dynamic> j) =>
      VisitDetailBooking(
        booking: Booking.fromJson(j),
        patient:
            PatientProfile.fromJson(j['patient'] as Map<String, dynamic>),
        address: Address.fromJson(j['address'] as Map<String, dynamic>),
        prescriptions: ((j['prescriptions'] as List?) ?? const [])
            .map((e) =>
                PrescriptionDocument.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        customer: CustomerRef.fromJson(j['customer'] as Map<String, dynamic>),
      );
}

/// GET `/customer/visits/:id` (`CustomerVisitDetail` = `CaregiverVisitDetail`):
/// the [Visit] plus its booking context, status history, note, review and
/// payments.
class CustomerVisitDetail {
  const CustomerVisitDetail({
    required this.visit,
    required this.booking,
    required this.statusHistory,
    this.note,
    this.review,
    this.payments,
  });

  final Visit visit;
  final VisitDetailBooking booking;
  final List<VisitStatusHistory> statusHistory;
  final VisitNote? note;
  final Review? review;
  final List<VisitPaymentSummary>? payments;

  factory CustomerVisitDetail.fromJson(Map<String, dynamic> j) =>
      CustomerVisitDetail(
        visit: Visit.fromJson(j),
        booking:
            VisitDetailBooking.fromJson(j['booking'] as Map<String, dynamic>),
        statusHistory: ((j['statusHistory'] as List?) ?? const [])
            .map((e) =>
                VisitStatusHistory.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        note: j['note'] == null
            ? null
            : VisitNote.fromJson(j['note'] as Map<String, dynamic>),
        review: j['review'] == null
            ? null
            : Review.fromJson(j['review'] as Map<String, dynamic>),
        payments: j['payments'] == null
            ? null
            : ((j['payments'] as List)
                .map((e) =>
                    VisitPaymentSummary.fromJson(e as Map<String, dynamic>))
                .toList(growable: false)),
      );
}
