import 'customer_enums.dart';
import 'refs.dart';

/// Market rate guide returned by `GET /care-requests/fee-guide`.
class FeeGuide {
  const FeeGuide({
    required this.specialty,
    required this.minRate,
    required this.maxRate,
    required this.suggestedRate,
    required this.presets,
    required this.caregiverCount,
  });

  final String specialty;
  final int minRate;
  final int maxRate;
  final int suggestedRate;
  final List<int> presets;
  final int caregiverCount;

  factory FeeGuide.fromJson(Map<String, dynamic> j) => FeeGuide(
        specialty: j['specialty'] as String? ?? 'NURSING',
        minRate: (j['minRate'] as num?)?.toInt() ?? 100000,
        maxRate: (j['maxRate'] as num?)?.toInt() ?? 500000,
        suggestedRate: (j['suggestedRate'] as num?)?.toInt() ?? 150000,
        presets: ((j['presets'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(growable: false),
        caregiverCount: (j['caregiverCount'] as num?)?.toInt() ?? 0,
      );
}

class CareOfferCaregiver {
  const CareOfferCaregiver({
    required this.id,
    required this.fullName,
    required this.specialty,
    required this.ratingAverage,
    required this.ratingCount,
    this.experienceYears,
    this.photoUrl,
    this.badge,
    this.ratePerVisit = 0,
  });

  final String id;
  final String fullName;
  final String specialty;
  final String ratingAverage;
  final int ratingCount;
  final int? experienceYears;
  final String? photoUrl;
  final String? badge;
  final int ratePerVisit;

  factory CareOfferCaregiver.fromJson(Map<String, dynamic> j) {
    final user = j['user'] as Map<String, dynamic>?;
    return CareOfferCaregiver(
      id: j['id'] as String,
      fullName: (user?['fullName'] as String? ?? j['fullName'] as String? ?? ''),
      specialty: j['specialty'] as String? ?? 'NURSING',
      ratingAverage: (j['ratingAverage'] ?? '0').toString(),
      ratingCount: (j['ratingCount'] as num?)?.toInt() ?? 0,
      experienceYears: (j['experienceYears'] as num?)?.toInt(),
      photoUrl: j['photoUrl'] as String?,
      badge: j['badge'] as String?,
      ratePerVisit: (j['ratePerVisit'] as num?)?.toInt() ?? 0,
    );
  }
}

class CareOfferWithCaregiver {
  const CareOfferWithCaregiver({
    required this.id,
    required this.caregiverId,
    required this.offeredRate,
    required this.distanceMeters,
    required this.etaMinutes,
    required this.status,
    required this.expiresAt,
    this.note,
    this.caregiverLat,
    this.caregiverLng,
    required this.caregiver,
  });

  final String id;
  final String caregiverId;
  final int offeredRate;
  final int distanceMeters;
  final int etaMinutes;
  final String status;
  final String expiresAt;
  final String? note;
  final double? caregiverLat;
  final double? caregiverLng;
  final CareOfferCaregiver caregiver;

  factory CareOfferWithCaregiver.fromJson(Map<String, dynamic> j) {
    final cgJson = (j['caregiver'] as Map<String, dynamic>?) ?? const {};
    return CareOfferWithCaregiver(
      id: j['id'] as String,
      caregiverId: j['caregiverId'] as String? ?? (cgJson['id'] as String? ?? ''),
      offeredRate: (j['offeredRate'] as num?)?.toInt() ?? 0,
      distanceMeters: (j['distanceMeters'] as num?)?.toInt() ?? 0,
      etaMinutes: (j['etaMinutes'] as num?)?.toInt() ?? 1,
      status: j['status'] as String? ?? 'PENDING',
      expiresAt: j['expiresAt'] as String? ?? '',
      note: j['note'] as String?,
      caregiverLat: (j['caregiverLat'] as num?)?.toDouble(),
      caregiverLng: (j['caregiverLng'] as num?)?.toDouble(),
      caregiver: CareOfferCaregiver.fromJson(cgJson),
    );
  }
}

/// Live care request (`CareRequest` returned by `POST/GET /care-requests`).
class CareRequest {
  const CareRequest({
    required this.id,
    required this.status,
    required this.specialty,
    required this.bookingType,
    required this.isUrgent,
    required this.offeredRate,
    required this.currentRadiusMeters,
    required this.maxRadiusMeters,
    required this.city,
    required this.lat,
    required this.lng,
    this.startDate,
    this.endDate,
    this.timeWindowStart,
    this.timeWindowEnd,
    this.recurrenceDays = const [],
    this.visitCount = 1,
    this.notes,
    this.bookingId,
    required this.expiresAt,
    required this.createdAt,
    this.patient,
    this.addressLabel,
    this.addressLine,
    this.offers = const [],
  });

  final String id;
  final String status; // 'OPEN' | 'ACCEPTED' | 'CANCELLED' | 'EXPIRED'
  final String specialty;
  final String bookingType;
  final bool isUrgent;
  final int offeredRate;
  final int currentRadiusMeters;
  final int maxRadiusMeters;
  final String city;
  final double lat;
  final double lng;
  final String? startDate;
  final String? endDate;
  final String? timeWindowStart;
  final String? timeWindowEnd;
  final List<int> recurrenceDays;
  final int visitCount;
  final String? notes;
  final String? bookingId;
  final String expiresAt;
  final String createdAt;
  final PatientRef? patient;
  final String? addressLabel;
  final String? addressLine;
  final List<CareOfferWithCaregiver> offers;

  factory CareRequest.fromJson(Map<String, dynamic> j) {
    final addr = j['address'] as Map<String, dynamic>?;
    final pat = j['patient'] as Map<String, dynamic>?;
    return CareRequest(
      id: j['id'] as String,
      status: j['status'] as String? ?? 'OPEN',
      specialty: j['specialty'] as String? ?? 'NURSING',
      bookingType: j['bookingType'] as String? ?? 'SINGLE',
      isUrgent: j['isUrgent'] as bool? ?? true,
      offeredRate: (j['offeredRate'] as num?)?.toInt() ?? 0,
      currentRadiusMeters: (j['currentRadiusMeters'] as num?)?.toInt() ?? 5000,
      maxRadiusMeters: (j['maxRadiusMeters'] as num?)?.toInt() ?? 50000,
      city: j['city'] as String? ?? (addr?['city'] as String? ?? ''),
      lat: (j['lat'] as num?)?.toDouble() ?? 0,
      lng: (j['lng'] as num?)?.toDouble() ?? 0,
      startDate: j['startDate'] as String?,
      endDate: j['endDate'] as String?,
      timeWindowStart: j['timeWindowStart'] as String?,
      timeWindowEnd: j['timeWindowEnd'] as String?,
      recurrenceDays: ((j['recurrenceDays'] as List?) ??
              (j['weekdays'] as List?) ??
              const [])
          .map((e) => (e as num).toInt())
          .toList(growable: false),
      visitCount: (j['visitCount'] as num?)?.toInt() ?? 1,
      notes: j['notes'] as String?,
      bookingId: j['bookingId'] as String?,
      expiresAt: j['expiresAt'] as String? ?? '',
      createdAt: j['createdAt'] as String? ?? '',
      patient: pat == null ? null : PatientRef.fromJson(pat),
      addressLabel: addr?['label'] as String?,
      addressLine: addr?['addressLine'] as String?,
      offers: ((j['offers'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CareOfferWithCaregiver.fromJson)
          .toList(growable: false),
    );
  }
}

class CreateCareRequestInput {
  const CreateCareRequestInput({
    required this.patientId,
    required this.addressId,
    required this.specialty,
    this.bookingType,
    this.isUrgent,
    this.startDate,
    this.endDate,
    this.timeWindowStart,
    this.timeWindowEnd,
    this.recurrenceDays,
    required this.offeredRate,
    this.notes,
  });

  final String patientId;
  final String addressId;
  final Specialty specialty;
  final BookingType? bookingType;
  final bool? isUrgent;
  final String? startDate;
  final String? endDate;
  final String? timeWindowStart;
  final String? timeWindowEnd;
  final List<int>? recurrenceDays;
  final int offeredRate;
  final String? notes;

  Map<String, dynamic> toJson() => {
        'patientId': patientId,
        'addressId': addressId,
        'specialty': specialty.wire,
        if (bookingType != null) 'bookingType': bookingType!.wire,
        if (isUrgent != null) 'isUrgent': isUrgent,
        if (startDate != null) 'startDate': startDate,
        if (endDate != null) 'endDate': endDate,
        if (timeWindowStart != null) 'timeWindowStart': timeWindowStart,
        if (timeWindowEnd != null) 'timeWindowEnd': timeWindowEnd,
        if (recurrenceDays != null && recurrenceDays!.isNotEmpty)
          'recurrenceDays': recurrenceDays,
        'offeredRate': offeredRate,
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
      };
}

class AcceptOfferResult {
  const AcceptOfferResult({
    required this.requestId,
    required this.offerId,
    required this.bookingId,
    this.visitId,
    this.agreedRate,
  });

  final String requestId;
  final String offerId;
  final String bookingId;
  final String? visitId;
  final int? agreedRate;

  factory AcceptOfferResult.fromJson(Map<String, dynamic> j) =>
      AcceptOfferResult(
        requestId: j['requestId'] as String? ?? '',
        offerId: j['offerId'] as String? ?? '',
        bookingId: j['bookingId'] as String? ?? '',
        visitId: j['visitId'] as String?,
        agreedRate: (j['agreedRate'] as num?)?.toInt(),
      );
}
