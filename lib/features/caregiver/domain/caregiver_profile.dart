import 'enums.dart';

/// A caregiver document record (`CaregiverDocument` in core.ts).
class CaregiverDocument {
  const CaregiverDocument({
    required this.id,
    required this.caregiverId,
    required this.type,
    required this.fileKey,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAt,
    this.url,
  });

  final String id;
  final String caregiverId;
  final DocType type;
  final String fileKey;
  final String mimeType;
  final int sizeBytes;
  final String createdAt;

  /// Short-lived presigned view URL, added by the API's `withFileUrl` when the
  /// document is returned inside the profile (`GET /caregiver/profile`).
  final String? url;

  factory CaregiverDocument.fromJson(Map<String, dynamic> j) => CaregiverDocument(
        id: j['id'] as String,
        caregiverId: j['caregiverId'] as String,
        type: DocType.fromWire(j['type'] as String),
        fileKey: j['fileKey'] as String,
        mimeType: j['mimeType'] as String,
        sizeBytes: j['sizeBytes'] as int,
        createdAt: j['createdAt'] as String,
        url: j['url'] as String?,
      );
}

/// Commission rate applied to a caregiver's visits (`CommissionRate` in core.ts).
class CommissionRate {
  const CommissionRate({
    required this.id,
    required this.category,
    required this.percentage,
    required this.effectiveFrom,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final Specialty category;

  /// Decimal(5,2) serialised as a string, e.g. "15.00".
  final String percentage;
  final String effectiveFrom;
  final String createdAt;
  final String updatedAt;

  factory CommissionRate.fromJson(Map<String, dynamic> j) => CommissionRate(
        id: j['id'] as String,
        category: Specialty.fromWire(j['category'] as String),
        percentage: j['percentage'] as String,
        effectiveFrom: j['effectiveFrom'] as String,
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}

/// The caregiver's own profile row (`CaregiverProfileRow` in caregiver.ts).
/// Money fields are integer paisa; Decimal fields (`ratingAverage`) are strings.
class CaregiverProfileRow {
  const CaregiverProfileRow({
    required this.id,
    required this.userId,
    required this.cnic,
    required this.licenseNumber,
    required this.licenseBody,
    required this.pmdcExpiryDate,
    required this.pncExpiryDate,
    required this.specialty,
    required this.experienceYears,
    required this.bio,
    required this.photoKey,
    required this.photoUrl,
    required this.serviceAreaCities,
    required this.ratePerVisit,
    required this.minRatePerVisit,
    required this.maxRatePerVisit,
    required this.commissionRateId,
    required this.verificationStatus,
    required this.approvedAt,
    required this.reverifyDueAt,
    required this.strikeCount,
    required this.ratingAverage,
    required this.ratingCount,
    required this.badge,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;

  /// Masked on GET ("***********11-1"); never display raw ciphertext from writes.
  final String? cnic;
  final String licenseNumber;
  final LicenseBody licenseBody;
  final String? pmdcExpiryDate;
  final String? pncExpiryDate;
  final Specialty specialty;
  final int? experienceYears;
  final String? bio;
  final String? photoKey;

  /// Short-lived presigned URL for [photoKey], resolved server-side on
  /// `GET /caregiver/profile`. Null when no photo has been uploaded.
  final String? photoUrl;

  /// `serviceArea.cities` from the API.
  final List<String> serviceAreaCities;
  final int ratePerVisit;
  final int? minRatePerVisit;
  final int? maxRatePerVisit;
  final String commissionRateId;
  final VerificationStatus verificationStatus;
  final String? approvedAt;
  final String? reverifyDueAt;

  /// Decline / late-arrival / no-show strikes on this account. Crossing the
  /// platform threshold auto-suspends the caregiver.
  final int strikeCount;
  final String ratingAverage;
  final int ratingCount;
  final CaregiverBadge? badge;
  final String createdAt;
  final String updatedAt;

  static List<String> _cities(Object? serviceArea) {
    if (serviceArea is Map && serviceArea['cities'] is List) {
      return (serviceArea['cities'] as List)
          .map((e) => e as String)
          .toList();
    }
    return const <String>[];
  }

  factory CaregiverProfileRow.fromJson(Map<String, dynamic> j) =>
      CaregiverProfileRow(
        id: j['id'] as String,
        userId: j['userId'] as String,
        cnic: j['cnic'] as String?,
        licenseNumber: (j['licenseNumber'] as String).toUpperCase(),
        licenseBody: LicenseBody.fromWire(j['licenseBody'] as String),
        pmdcExpiryDate: j['pmdcExpiryDate'] as String?,
        pncExpiryDate: j['pncExpiryDate'] as String?,
        specialty: Specialty.fromWire(j['specialty'] as String),
        experienceYears: j['experienceYears'] as int?,
        bio: j['bio'] as String?,
        photoKey: j['photoKey'] as String?,
        photoUrl: j['photoUrl'] as String?,
        serviceAreaCities: _cities(j['serviceArea']),
        ratePerVisit: j['ratePerVisit'] as int,
        minRatePerVisit: j['minRatePerVisit'] as int?,
        maxRatePerVisit: j['maxRatePerVisit'] as int?,
        commissionRateId: j['commissionRateId'] as String,
        verificationStatus:
            VerificationStatus.fromWire(j['verificationStatus'] as String),
        approvedAt: j['approvedAt'] as String?,
        reverifyDueAt: j['reverifyDueAt'] as String?,
        strikeCount: j['strikeCount'] as int? ?? 0,
        ratingAverage: j['ratingAverage'] as String? ?? '0',
        ratingCount: j['ratingCount'] as int? ?? 0,
        badge: j['badge'] == null
            ? null
            : CaregiverBadge.fromWire(j['badge'] as String),
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}

/// A periodic credential review record (`CredentialReview` in caregiver.ts).
class CredentialReview {
  const CredentialReview({
    required this.id,
    required this.caregiverId,
    required this.reviewerId,
    required this.kind,
    required this.decision,
    required this.reason,
    required this.decidedAt,
  });

  final String id;
  final String caregiverId;
  final String reviewerId;
  final String kind; // 'INITIAL' | 'PERIODIC'
  final String decision; // 'APPROVED' | 'REJECTED'
  final String? reason;
  final String decidedAt;

  factory CredentialReview.fromJson(Map<String, dynamic> j) => CredentialReview(
        id: j['id'] as String,
        caregiverId: j['caregiverId'] as String,
        reviewerId: j['reviewerId'] as String,
        kind: j['kind'] as String,
        decision: j['decision'] as String,
        reason: j['reason'] as String?,
        decidedAt: j['decidedAt'] as String,
      );
}

/// GET /caregiver/profile — the profile plus its documents, reviews and
/// live-availability flags (`MyCaregiverProfile` in caregiver.ts).
class MyCaregiverProfile {
  const MyCaregiverProfile({
    required this.profile,
    required this.documents,
    required this.credentialReviews,
    required this.commissionRate,
    required this.acceptingImmediate,
    required this.availableNow,
  });

  final CaregiverProfileRow profile;
  final List<CaregiverDocument> documents;

  /// Latest 5, newest first.
  final List<CredentialReview> credentialReviews;
  final CommissionRate commissionRate;

  /// Opted in to immediate (ASAP / emergency) requests.
  final bool acceptingImmediate;

  /// Live right now: opted in AND a fresh GPS fix AND not mid-visit / blacked out.
  final bool availableNow;

  factory MyCaregiverProfile.fromJson(Map<String, dynamic> j) =>
      MyCaregiverProfile(
        profile: CaregiverProfileRow.fromJson(j),
        documents: ((j['documents'] as List<dynamic>?) ?? const [])
            .map((e) => CaregiverDocument.fromJson(e as Map<String, dynamic>))
            .toList(),
        credentialReviews:
            ((j['credentialReviews'] as List<dynamic>?) ?? const [])
                .map((e) => CredentialReview.fromJson(e as Map<String, dynamic>))
                .toList(),
        commissionRate: CommissionRate.fromJson(
            j['commissionRate'] as Map<String, dynamic>),
        acceptingImmediate: j['acceptingImmediate'] as bool? ?? false,
        availableNow: j['availableNow'] as bool? ?? false,
      );
}

/// POST /caregiver/register body (`RegisterCaregiverInput` in caregiver.ts).
class RegisterCaregiverInput {
  const RegisterCaregiverInput({
    required this.cnic,
    required this.licenseNumber,
    required this.licenseBody,
    required this.specialty,
    this.experienceYears,
    this.bio,
    required this.serviceCities,
    required this.ratePerVisit,
    this.minRatePerVisit,
    this.maxRatePerVisit,
    this.pmdcExpiryDate,
    this.pncExpiryDate,
  });

  /// Exactly 15 chars, e.g. "35201-1234567-1".
  final String cnic;
  final String licenseNumber;
  final LicenseBody licenseBody;
  final Specialty specialty;
  final int? experienceYears;
  final String? bio;
  final List<String> serviceCities;

  /// Paisa, min 1000 (Rs 10).
  final int ratePerVisit;
  final int? minRatePerVisit;
  final int? maxRatePerVisit;
  final String? pmdcExpiryDate;
  final String? pncExpiryDate;

  Map<String, dynamic> toJson() => {
        'cnic': cnic,
        'licenseNumber': licenseNumber.toUpperCase(),
        'licenseBody': licenseBody.wire,
        'specialty': specialty.wire,
        if (experienceYears != null) 'experienceYears': experienceYears,
        if (bio != null) 'bio': bio,
        'serviceCities': serviceCities,
        'ratePerVisit': ratePerVisit,
        if (minRatePerVisit != null) 'minRatePerVisit': minRatePerVisit,
        if (maxRatePerVisit != null) 'maxRatePerVisit': maxRatePerVisit,
        if (pmdcExpiryDate != null) 'pmdcExpiryDate': pmdcExpiryDate,
        if (pncExpiryDate != null) 'pncExpiryDate': pncExpiryDate,
      };
}

/// PATCH /caregiver/profile body (`UpdateCaregiverProfileInput`). All optional.
class UpdateCaregiverProfileInput {
  const UpdateCaregiverProfileInput({
    this.specialty,
    this.ratePerVisit,
    this.minRatePerVisit,
    this.maxRatePerVisit,
    this.serviceCities,
    this.bio,
    this.experienceYears,
    this.pmdcExpiryDate,
    this.pncExpiryDate,
  });

  final Specialty? specialty;
  final int? ratePerVisit;
  final int? minRatePerVisit;
  final int? maxRatePerVisit;
  final List<String>? serviceCities;
  final String? bio;
  final int? experienceYears;
  final String? pmdcExpiryDate;
  final String? pncExpiryDate;

  Map<String, dynamic> toJson() => {
        if (specialty != null) 'specialty': specialty!.wire,
        if (ratePerVisit != null) 'ratePerVisit': ratePerVisit,
        if (minRatePerVisit != null) 'minRatePerVisit': minRatePerVisit,
        if (maxRatePerVisit != null) 'maxRatePerVisit': maxRatePerVisit,
        if (serviceCities != null) 'serviceCities': serviceCities,
        if (bio != null) 'bio': bio,
        if (experienceYears != null) 'experienceYears': experienceYears,
        if (pmdcExpiryDate != null) 'pmdcExpiryDate': pmdcExpiryDate,
        if (pncExpiryDate != null) 'pncExpiryDate': pncExpiryDate,
      };
}

/// A sub-city coverage zone (`CaregiverServiceArea` in caregiver.ts).
class CaregiverServiceArea {
  const CaregiverServiceArea({
    required this.id,
    required this.caregiverId,
    required this.city,
    required this.label,
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
  });

  final String id;
  final String caregiverId;
  final String city;
  final String? label;

  /// Decimal strings.
  final String latitude;
  final String longitude;
  final int radiusMeters;

  factory CaregiverServiceArea.fromJson(Map<String, dynamic> j) =>
      CaregiverServiceArea(
        id: j['id'] as String,
        caregiverId: j['caregiverId'] as String,
        city: j['city'] as String,
        label: j['label'] as String?,
        latitude: j['latitude'].toString(),
        longitude: j['longitude'].toString(),
        radiusMeters: j['radiusMeters'] as int,
      );
}

/// PUT /caregiver/service-areas item (`ServiceAreaInput`).
class ServiceAreaInput {
  const ServiceAreaInput({
    required this.city,
    this.label,
    required this.lat,
    required this.lng,
    this.radiusMeters,
  });

  final String city;
  final String? label;
  final double lat;
  final double lng;
  final int? radiusMeters;

  Map<String, dynamic> toJson() => {
        'city': city,
        if (label != null) 'label': label,
        'lat': lat,
        'lng': lng,
        if (radiusMeters != null) 'radiusMeters': radiusMeters,
      };
}
