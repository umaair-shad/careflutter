import '../../../core/util/text_format.dart';
import 'booking.dart';
import 'enums.dart';

/// A scheduled visit (`Visit` in caregiver.ts). Lat/lng are Decimal strings.
class Visit {
  const Visit({
    required this.id,
    required this.bookingId,
    required this.scheduledDate,
    required this.timeWindowStart,
    required this.timeWindowEnd,
    required this.status,
    required this.enRouteAt,
    required this.checkInAt,
    required this.checkOutAt,
    required this.checkInMethod,
    required this.checkOutMethod,
    required this.checkInLat,
    required this.checkInLng,
    required this.checkOutLat,
    required this.checkOutLng,
    required this.rescheduledFromId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String bookingId;
  final String scheduledDate;
  final String timeWindowStart;
  final String timeWindowEnd;
  final VisitStatus status;
  final String? enRouteAt;
  final String? checkInAt;
  final String? checkOutAt;
  final CheckMethod? checkInMethod;
  final CheckMethod? checkOutMethod;
  final String? checkInLat;
  final String? checkInLng;
  final String? checkOutLat;
  final String? checkOutLng;
  final String? rescheduledFromId;
  final String createdAt;
  final String updatedAt;

  static String? _dec(Object? v) => v?.toString();

  factory Visit.fromJson(Map<String, dynamic> j) => Visit(
        id: j['id'] as String,
        bookingId: j['bookingId'] as String,
        scheduledDate: j['scheduledDate'] as String,
        timeWindowStart: j['timeWindowStart'] as String,
        timeWindowEnd: j['timeWindowEnd'] as String,
        status: VisitStatus.fromWire(j['status'] as String),
        enRouteAt: j['enRouteAt'] as String?,
        checkInAt: j['checkInAt'] as String?,
        checkOutAt: j['checkOutAt'] as String?,
        checkInMethod: j['checkInMethod'] == null
            ? null
            : CheckMethod.fromWire(j['checkInMethod'] as String),
        checkOutMethod: j['checkOutMethod'] == null
            ? null
            : CheckMethod.fromWire(j['checkOutMethod'] as String),
        checkInLat: _dec(j['checkInLat']),
        checkInLng: _dec(j['checkInLng']),
        checkOutLat: _dec(j['checkOutLat']),
        checkOutLng: _dec(j['checkOutLng']),
        rescheduledFromId: j['rescheduledFromId'] as String?,
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}

/// A visit status transition (`VisitStatusHistory`).
class VisitStatusHistory {
  const VisitStatusHistory({
    required this.id,
    required this.visitId,
    required this.fromStatus,
    required this.toStatus,
    required this.actorId,
    required this.at,
  });

  final String id;
  final String visitId;
  final VisitStatus? fromStatus;
  final VisitStatus toStatus;
  final String? actorId;
  final String at;

  factory VisitStatusHistory.fromJson(Map<String, dynamic> j) =>
      VisitStatusHistory(
        id: j['id'] as String,
        visitId: j['visitId'] as String,
        fromStatus: j['fromStatus'] == null
            ? null
            : VisitStatus.fromWire(j['fromStatus'] as String),
        toStatus: VisitStatus.fromWire(j['toStatus'] as String),
        actorId: j['actorId'] as String?,
        at: j['at'] as String,
      );
}

/// A caregiver's visit note (`VisitNote`).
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
        visitId: j['visitId'] as String,
        caregiverId: j['caregiverId'] as String,
        summary: j['summary'] as String,
        submittedAt: j['submittedAt'] as String,
      );
}

/// A customer's review of a visit (`Review`).
class Review {
  const Review({
    required this.id,
    required this.visitId,
    required this.customerId,
    required this.caregiverId,
    required this.rating,
    required this.comment,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String visitId;
  final String customerId;
  final String caregiverId;
  final int rating;
  final String? comment;
  final String createdAt;
  final String updatedAt;

  factory Review.fromJson(Map<String, dynamic> j) => Review(
        id: j['id'] as String,
        visitId: j['visitId'] as String,
        customerId: j['customerId'] as String,
        caregiverId: j['caregiverId'] as String,
        rating: j['rating'] as int,
        comment: j['comment'] as String?,
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}

/// `payments` item on GET /caregiver/visits/:id (`VisitPaymentSummary`).
class VisitPaymentSummary {
  const VisitPaymentSummary({
    required this.id,
    required this.method,
    required this.status,
    required this.amount,
    required this.caregiverAmount,
    required this.paidAt,
    required this.customerConfirmedAt,
    required this.caregiverConfirmedAt,
  });

  final String id;
  final PaymentMethod method;
  final PaymentStatus status;
  final int amount;
  final int caregiverAmount;
  final String? paidAt;
  final String? customerConfirmedAt;
  final String? caregiverConfirmedAt;

  factory VisitPaymentSummary.fromJson(Map<String, dynamic> j) =>
      VisitPaymentSummary(
        id: j['id'] as String,
        method: PaymentMethod.fromWire(j['method'] as String),
        status: PaymentStatus.fromWire(j['status'] as String),
        amount: j['amount'] as int,
        caregiverAmount: j['caregiverAmount'] as int,
        paidAt: j['paidAt'] as String?,
        customerConfirmedAt: j['customerConfirmedAt'] as String?,
        caregiverConfirmedAt: j['caregiverConfirmedAt'] as String?,
      );
}

/// Customer reference carried on [CaregiverVisitDetail].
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
        fullName: capitalizeName(j['fullName'] as String? ?? ''),
      );
}

/// POST /caregiver/visits/:id/check-in | check-out body (`CheckInInput`).
class CheckInInput {
  const CheckInInput({this.method, this.lat, this.lng, this.accuracy, this.code});

  final CheckMethod? method;
  final double? lat;
  final double? lng;

  /// Device-reported GPS accuracy in metres; the server uses it only to
  /// forgive drift at the geofence boundary.
  final double? accuracy;
  final String? code;

  Map<String, dynamic> toJson() => {
        if (method != null) 'method': method!.wire,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (accuracy != null) 'accuracy': accuracy,
        if (code != null) 'code': code,
      };
}

/// GET /caregiver/visits item (`CaregiverVisitListItem`). The embedded booking
/// carries a trimmed patient (`name` + `relationship`) and the address.
class CaregiverVisitListItem {
  const CaregiverVisitListItem({
    required this.visit,
    required this.booking,
    required this.patient,
    required this.address,
  });

  final Visit visit;
  final Booking booking;
  final PatientRef patient;
  final Address address;

  factory CaregiverVisitListItem.fromJson(Map<String, dynamic> j) {
    final booking = j['booking'] as Map<String, dynamic>;
    return CaregiverVisitListItem(
      visit: Visit.fromJson(j),
      booking: Booking.fromJson(booking),
      patient: PatientRef.fromJson(booking['patient'] as Map<String, dynamic>),
      address: Address.fromJson(booking['address'] as Map<String, dynamic>),
    );
  }
}

/// GET /caregiver/visits/:id and POST …/note (`CaregiverVisitDetail`).
class CaregiverVisitDetail {
  const CaregiverVisitDetail({
    required this.visit,
    required this.booking,
    required this.patient,
    required this.address,
    required this.prescriptions,
    required this.customer,
    required this.statusHistory,
    required this.note,
    required this.review,
    required this.payments,
  });

  final Visit visit;
  final Booking booking;
  final PatientProfile patient;
  final Address address;
  final List<PrescriptionDocument> prescriptions;
  final CustomerRef customer;
  final List<VisitStatusHistory> statusHistory;
  final VisitNote? note;
  final Review? review;

  /// The visit's payments, so the caregiver can confirm cash by id.
  final List<VisitPaymentSummary> payments;

  factory CaregiverVisitDetail.fromJson(Map<String, dynamic> j) {
    final booking = j['booking'] as Map<String, dynamic>;
    return CaregiverVisitDetail(
      visit: Visit.fromJson(j),
      booking: Booking.fromJson(booking),
      patient:
          PatientProfile.fromJson(booking['patient'] as Map<String, dynamic>),
      address: Address.fromJson(booking['address'] as Map<String, dynamic>),
      prescriptions: ((booking['prescriptions'] as List<dynamic>?) ?? const [])
          .map((e) => PrescriptionDocument.fromJson(e as Map<String, dynamic>))
          .toList(),
      customer: CustomerRef.fromJson(booking['customer'] as Map<String, dynamic>),
      statusHistory: ((j['statusHistory'] as List<dynamic>?) ?? const [])
          .map((e) => VisitStatusHistory.fromJson(e as Map<String, dynamic>))
          .toList(),
      note: j['note'] == null
          ? null
          : VisitNote.fromJson(j['note'] as Map<String, dynamic>),
      review: j['review'] == null
          ? null
          : Review.fromJson(j['review'] as Map<String, dynamic>),
      payments: ((j['payments'] as List<dynamic>?) ?? const [])
          .map((e) => VisitPaymentSummary.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
