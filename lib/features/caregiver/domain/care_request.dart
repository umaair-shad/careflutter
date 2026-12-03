/// A live or scheduled broadcast request returned by `GET /caregiver/care-requests/radar`.
class CaregiverRadarRequest {
  const CaregiverRadarRequest({
    required this.id,
    required this.specialty,
    required this.bookingType,
    required this.isUrgent,
    required this.city,
    required this.addressPreview,
    required this.lat,
    required this.lng,
    required this.patientFirstName,
    this.patientGender,
    required this.offeredRate,
    this.minRatePerVisit,
    this.maxRatePerVisit,
    required this.visitCount,
    this.startDate,
    this.endDate,
    this.timeWindowStart,
    this.timeWindowEnd,
    this.recurrenceDays = const [],
    required this.distanceMeters,
    required this.etaMinutes,
    required this.currentRadiusMeters,
    required this.expiresAt,
    this.createdAt,
    this.notes,
    this.myOffer,
  });

  final String id;
  final String specialty;
  final String bookingType; // 'SINGLE' | 'RECURRING'
  final bool isUrgent;
  final String city;
  final String addressPreview;
  final double lat;
  final double lng;
  final String patientFirstName;
  final String? patientGender;
  final int offeredRate; // paisa
  final int? minRatePerVisit;
  final int? maxRatePerVisit;
  final int visitCount;
  final String? startDate;
  final String? endDate;
  final String? timeWindowStart;
  final String? timeWindowEnd;
  final List<int> recurrenceDays;
  final int distanceMeters;
  final int etaMinutes;
  final int currentRadiusMeters;
  final String expiresAt;
  final String? createdAt;
  final String? notes;
  final CareOfferSummary? myOffer;

  String get scheduledDate => startDate ?? '';

  factory CaregiverRadarRequest.fromJson(Map<String, dynamic> j) =>
      CaregiverRadarRequest(
        id: j['id'] as String,
        specialty: j['specialty'] as String? ?? 'NURSING',
        bookingType: j['bookingType'] as String? ?? 'SINGLE',
        isUrgent: j['isUrgent'] as bool? ?? true,
        city: j['city'] as String? ?? '',
        addressPreview: j['addressPreview'] as String? ?? '',
        lat: (j['lat'] as num?)?.toDouble() ?? 0,
        lng: (j['lng'] as num?)?.toDouble() ?? 0,
        patientFirstName: j['patientFirstName'] as String? ?? '',
        patientGender: j['patientGender'] as String?,
        offeredRate: (j['offeredRate'] as num?)?.toInt() ?? 0,
        minRatePerVisit: (j['minRatePerVisit'] as num?)?.toInt(),
        maxRatePerVisit: (j['maxRatePerVisit'] as num?)?.toInt(),
        visitCount: (j['visitCount'] as num?)?.toInt() ?? 1,
        startDate:
            (j['startDate'] as String?) ?? (j['scheduledDate'] as String?),
        endDate: j['endDate'] as String?,
        timeWindowStart: j['timeWindowStart'] as String?,
        timeWindowEnd: j['timeWindowEnd'] as String?,
        recurrenceDays: ((j['recurrenceDays'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(growable: false),
        distanceMeters: (j['distanceMeters'] as num?)?.toInt() ?? 0,
        etaMinutes: (j['etaMinutes'] as num?)?.toInt() ?? 1,
        currentRadiusMeters: (j['currentRadiusMeters'] as num?)?.toInt() ?? 5000,
        expiresAt: j['expiresAt'] as String? ?? '',
        createdAt: j['createdAt'] as String?,
        notes: j['notes'] as String?,
        myOffer: j['myOffer'] == null
            ? null
            : CareOfferSummary.fromJson(j['myOffer'] as Map<String, dynamic>),
      );
}

class CareOfferSummary {
  const CareOfferSummary({
    required this.id,
    required this.offeredRate,
    required this.status,
    required this.expiresAt,
    this.note,
  });

  final String id;
  final int offeredRate;
  final String status; // 'PENDING' | 'REJECTED' | 'DECLINED' | 'ACCEPTED' | 'EXPIRED'
  final String expiresAt;
  final String? note;

  factory CareOfferSummary.fromJson(Map<String, dynamic> j) => CareOfferSummary(
        id: j['id'] as String,
        offeredRate: (j['offeredRate'] as num?)?.toInt() ?? 0,
        status: j['status'] as String? ?? 'PENDING',
        expiresAt: j['expiresAt'] as String? ?? '',
        note: j['note'] as String?,
      );
}

class CaregiverRadarResponse {
  const CaregiverRadarResponse({
    required this.online,
    required this.availableNow,
    this.acceptingImmediate = false,
    this.busyUrgent = false,
    this.caregiverLat,
    this.caregiverLng,
    required this.items,
  });

  final bool online;
  final bool availableNow;
  final bool acceptingImmediate;
  final bool busyUrgent;
  final double? caregiverLat;
  final double? caregiverLng;
  final List<CaregiverRadarRequest> items;

  factory CaregiverRadarResponse.fromJson(Map<String, dynamic> j) =>
      CaregiverRadarResponse(
        online: j['online'] as bool? ?? false,
        availableNow: j['availableNow'] as bool? ?? false,
        acceptingImmediate: j['acceptingImmediate'] as bool? ?? false,
        busyUrgent: j['busyUrgent'] as bool? ?? false,
        caregiverLat:
            (j['caregiverLat'] as num?)?.toDouble() ?? (j['lat'] as num?)?.toDouble(),
        caregiverLng:
            (j['caregiverLng'] as num?)?.toDouble() ?? (j['lng'] as num?)?.toDouble(),
        items: ((j['items'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CaregiverRadarRequest.fromJson)
            .toList(growable: false),
      );
}

class CareOfferResult {
  const CareOfferResult({
    required this.id,
    required this.requestId,
    required this.caregiverId,
    required this.offeredRate,
    required this.status,
    required this.expiresAt,
    this.note,
  });

  final String id;
  final String requestId;
  final String caregiverId;
  final int offeredRate;
  final String status;
  final String expiresAt;
  final String? note;

  factory CareOfferResult.fromJson(Map<String, dynamic> j) => CareOfferResult(
        id: j['id'] as String? ?? '',
        requestId: j['requestId'] as String? ?? '',
        caregiverId: j['caregiverId'] as String? ?? '',
        offeredRate: (j['offeredRate'] as num?)?.toInt() ?? 0,
        status: j['status'] as String? ?? 'PENDING',
        expiresAt: j['expiresAt'] as String? ?? '',
        note: j['note'] as String?,
      );
}
