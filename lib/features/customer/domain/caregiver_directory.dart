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

/// GET `/caregivers` item (`CaregiverSearchItem`): a public, approved caregiver.
/// `ratePerVisit` is paisa; `ratingAverage` is a Decimal string.
class CaregiverSearchItem {
  const CaregiverSearchItem({
    required this.id,
    required this.specialty,
    required this.ratePerVisit,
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

/// GET `/caregivers/:id` (`PublicCaregiver`): a search item plus licensing and
/// availability.
class PublicCaregiver {
  const PublicCaregiver({
    required this.caregiver,
    required this.licenseNumber,
    required this.licenseBody,
    required this.createdAt,
    required this.availabilityRules,
  });

  final CaregiverSearchItem caregiver;
  final String licenseNumber;
  final String licenseBody; // LicenseBody
  final String createdAt;
  final List<AvailabilityWindow> availabilityRules;

  factory PublicCaregiver.fromJson(Map<String, dynamic> j) => PublicCaregiver(
        caregiver: CaregiverSearchItem.fromJson(j),
        licenseNumber: j['licenseNumber'] as String? ?? '',
        licenseBody: j['licenseBody'] as String? ?? '',
        createdAt: j['createdAt'] as String? ?? '',
        availabilityRules: ((j['availabilityRules'] as List?) ?? const [])
            .map((e) => AvailabilityWindow.fromJson(e as Map<String, dynamic>))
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
  });

  final CaregiverSearchItem caregiver;
  final num distanceMeters;
  final num etaMinutes;
  final bool availableNow;

  factory NearbyCaregiver.fromJson(Map<String, dynamic> j) => NearbyCaregiver(
        caregiver: CaregiverSearchItem.fromJson(j),
        distanceMeters: (j['distanceMeters'] as num?) ?? 0,
        etaMinutes: (j['etaMinutes'] as num?) ?? 0,
        availableNow: j['availableNow'] as bool? ?? false,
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
