import 'refs.dart';

/// A weekly availability window exposed on a public profile
/// (`Pick<AvailabilityRule, 'dayOfWeek' | 'startTime' | 'endTime'>`).
/// `dayOfWeek`: 0 = Sunday … 6 = Saturday.
class AvailabilityWindow {
  const AvailabilityWindow({
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
  });

  final int dayOfWeek;
  final String startTime;
  final String endTime;

  factory AvailabilityWindow.fromJson(Map<String, dynamic> j) =>
      AvailabilityWindow(
        dayOfWeek: (j['dayOfWeek'] as num).toInt(),
        startTime: j['startTime'] as String? ?? '',
        endTime: j['endTime'] as String? ?? '',
      );
}

/// A blackout range published on a public profile (`availabilityBlocks`).
/// Dates are ISO `YYYY-MM-DD`, inclusive — the same values the booking API
/// rejects at submit, so the booking form can warn before the customer fills
/// in the whole request.
class AvailabilityBlock {
  const AvailabilityBlock({
    required this.startDate,
    required this.endDate,
    this.reason,
  });

  final String startDate;
  final String endDate;
  final String? reason;

  factory AvailabilityBlock.fromJson(Map<String, dynamic> j) => AvailabilityBlock(
        startDate: j['startDate'] as String? ?? '',
        endDate: j['endDate'] as String? ?? '',
        reason: j['reason'] as String?,
      );

  bool covers(String isoDate) =>
      startDate.isNotEmpty &&
      endDate.isNotEmpty &&
      isoDate.compareTo(startDate) >= 0 &&
      isoDate.compareTo(endDate) <= 0;
}

/// A committed time window on a public caregiver profile (`busySlots`).
class BusySlot {
  const BusySlot({
    required this.date,
    required this.timeWindowStart,
    required this.timeWindowEnd,
  });

  final String date;
  final String timeWindowStart;
  final String timeWindowEnd;

  factory BusySlot.fromJson(Map<String, dynamic> j) => BusySlot(
        date: (j['date'] as String? ?? '').slice(0, 10),
        timeWindowStart: j['timeWindowStart'] as String? ?? '',
        timeWindowEnd: j['timeWindowEnd'] as String? ?? '',
      );
}

extension on String {
  String slice(int start, int end) =>
      length >= end ? substring(start, end) : this;
}

/// GET `/caregivers` item (`CaregiverSearchItem`): a public, approved caregiver.
/// `ratePerVisit` is paisa; `ratingAverage` is a Decimal string.
class CaregiverSearchItem {
  const CaregiverSearchItem({
    required this.id,
    required this.specialty,
    required this.ratePerVisit,
    this.minRatePerVisit,
    this.maxRatePerVisit,
    this.onActiveVisit = false,
    this.experienceYears,
    this.bio,
    required this.ratingAverage,
    required this.ratingCount,
    required this.serviceArea,
    required this.user,
    this.photoUrl,
    this.badge,
  });

  final String id;
  final String specialty; // Specialty
  final int ratePerVisit;
  final int? minRatePerVisit;
  final int? maxRatePerVisit;
  final bool onActiveVisit;
  final int? experienceYears;
  final String? bio;
  final String ratingAverage;
  final int ratingCount;
  final ServiceArea serviceArea;
  final UserNameRef user;
  final String? photoUrl;
  final String? badge; // CaregiverBadge

  factory CaregiverSearchItem.fromJson(Map<String, dynamic> j) =>
      CaregiverSearchItem(
        id: j['id'] as String,
        specialty: j['specialty'] as String,
        ratePerVisit: (j['ratePerVisit'] as num?)?.toInt() ?? 0,
        minRatePerVisit: (j['minRatePerVisit'] as num?)?.toInt(),
        maxRatePerVisit: (j['maxRatePerVisit'] as num?)?.toInt(),
        onActiveVisit: j['onActiveVisit'] as bool? ?? false,
        experienceYears: (j['experienceYears'] as num?)?.toInt(),
        bio: j['bio'] as String?,
        ratingAverage: j['ratingAverage'] as String? ?? '0',
        ratingCount: (j['ratingCount'] as num?)?.toInt() ?? 0,
        serviceArea:
            ServiceArea.fromJson(j['serviceArea'] as Map<String, dynamic>),
        user: UserNameRef.fromJson(j['user'] as Map<String, dynamic>),
        photoUrl: j['photoUrl'] as String?,
        badge: j['badge'] as String?,
      );
}

/// One covered area pin returned on a public caregiver profile (`serviceAreas`).
class PublicServiceArea {
  const PublicServiceArea({
    required this.city,
    this.label,
    this.radiusKm,
  });

  final String city;
  final String? label;
  final num? radiusKm;

  factory PublicServiceArea.fromJson(Map<String, dynamic> j) {
    final radiusMeters = j['radiusMeters'] as num?;
    final radiusKm = j['radiusKm'] as num? ??
        (radiusMeters != null ? (radiusMeters / 1000) : null);
    return PublicServiceArea(
      city: j['city'] as String? ?? '',
      label: j['label'] as String?,
      radiusKm: radiusKm,
    );
  }
}

/// GET `/caregivers/:id` (`PublicCaregiver`): a search item plus licensing,
/// availability, live availability status, and covered areas.
class PublicCaregiver {
  const PublicCaregiver({
    required this.caregiver,
    required this.licenseNumber,
    required this.licenseBody,
    required this.createdAt,
    this.availabilityRules = const [],
    this.availableNow = false,
    this.availabilityBlocks = const [],
    this.serviceAreas = const [],
    this.busySlots = const [],
  });

  final CaregiverSearchItem caregiver;
  final String licenseNumber;
  final String licenseBody; // LicenseBody
  final String createdAt;
  final List<AvailabilityWindow> availabilityRules;
  final bool availableNow;
  final List<AvailabilityBlock> availabilityBlocks;
  final List<PublicServiceArea> serviceAreas;
  final List<BusySlot> busySlots;

  factory PublicCaregiver.fromJson(Map<String, dynamic> j) => PublicCaregiver(
        caregiver: CaregiverSearchItem.fromJson(j),
        licenseNumber: (j['licenseNumber'] as String? ?? '').toUpperCase(),
        licenseBody: j['licenseBody'] as String? ?? '',
        createdAt: j['createdAt'] as String? ?? '',
        availabilityRules: ((j['availabilityRules'] as List?) ?? const [])
            .map((e) => AvailabilityWindow.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        availableNow: j['availableNow'] as bool? ?? false,
        availabilityBlocks: ((j['availabilityBlocks'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(AvailabilityBlock.fromJson)
            .toList(growable: false),
        serviceAreas: ((j['serviceAreas'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PublicServiceArea.fromJson)
            .toList(growable: false),
        busySlots: ((j['busySlots'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(BusySlot.fromJson)
            .toList(growable: false),
      );
}

/// GET `/caregivers/nearby` item (`NearbyCaregiver`): a search item plus
/// distance / ETA for the emergency flow.
class NearbyCaregiver {
  const NearbyCaregiver({
    required this.caregiver,
    required this.distanceMeters,
    required this.etaMinutes,
    required this.availableNow,
    this.lat,
    this.lng,
  });

  final CaregiverSearchItem caregiver;
  final num distanceMeters;
  final num etaMinutes;
  final bool availableNow;
  final double? lat;
  final double? lng;

  factory NearbyCaregiver.fromJson(Map<String, dynamic> j) => NearbyCaregiver(
        caregiver: CaregiverSearchItem.fromJson(j),
        distanceMeters: (j['distanceMeters'] as num?) ?? 0,
        etaMinutes: (j['etaMinutes'] as num?) ?? 0,
        availableNow: j['availableNow'] as bool? ?? false,
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
      );
}

/// GET `/promos/quote` (`PromoQuote`): a per-visit discount preview. Amounts in
/// paisa.
class PromoQuote {
  const PromoQuote({
    required this.code,
    required this.discountAmount,
    required this.perVisitAfterDiscount,
  });

  final String code;
  final int discountAmount;
  final int perVisitAfterDiscount;

  factory PromoQuote.fromJson(Map<String, dynamic> j) => PromoQuote(
        code: j['code'] as String? ?? '',
        discountAmount: (j['discountAmount'] as num?)?.toInt() ?? 0,
        perVisitAfterDiscount:
            (j['perVisitAfterDiscount'] as num?)?.toInt() ?? 0,
      );
}
