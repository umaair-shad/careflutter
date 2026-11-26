import '../../../core/util/text_format.dart';
import 'caregiver_stage.dart';

/// Reference to a caregiver's profile carried on [Me].
class CaregiverProfileRef {
  const CaregiverProfileRef({required this.id, required this.verificationStatus});
  final String id;
  final String verificationStatus; // e.g. 'APPROVED', 'PENDING', 'REJECTED'

  factory CaregiverProfileRef.fromJson(Map<String, dynamic> j) =>
      CaregiverProfileRef(
        id: j['id'] as String,
        verificationStatus: j['verificationStatus'] as String? ?? 'PENDING',
      );
}

/// The current user (GET /customer/me or /caregiver/me), ported from
/// `carenative/src/api/types/caregiver.ts` (`Me`).
class Me {
  const Me({
    required this.id,
    required this.phone,
    required this.role,
    required this.fullName,
    this.email,
    this.photoUrl,
    this.preferredLanguage,
    this.status,
    this.caregiverProfile,
  });

  final String id;
  final String phone;
  final String role; // 'CUSTOMER' | 'CAREGIVER' | 'ADMIN'
  final String fullName;
  final String? email;
  final String? photoUrl;
  final String? preferredLanguage;
  final String? status;
  final CaregiverProfileRef? caregiverProfile;

  factory Me.fromJson(Map<String, dynamic> j) => Me(
        id: j['id'] as String,
        phone: j['phone'] as String? ?? '',
        role: j['role'] as String,
        fullName: capitalizeName(j['fullName'] as String? ?? ''),
        email: j['email'] as String?,
        photoUrl: j['photoUrl'] as String?,
        preferredLanguage: j['preferredLanguage'] as String?,
        status: j['status'] as String?,
        caregiverProfile: j['caregiverProfile'] == null
            ? null
            : CaregiverProfileRef.fromJson(
                j['caregiverProfile'] as Map<String, dynamic>),
      );

  /// Caregiver placement: onboarding (no profile) → pending → approved.
  CaregiverStage get caregiverStage => caregiverProfile == null
      ? CaregiverStage.onboarding
      : caregiverProfile!.verificationStatus == 'APPROVED'
          ? CaregiverStage.approved
          : CaregiverStage.pending;
}
