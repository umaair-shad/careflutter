import '../../../core/util/text_format.dart';

/// PATCH `/customer/me` response: the updated subset of the profile
/// (`Pick<Me, 'id' | 'phone' | 'fullName' | 'preferredLanguage'>`). The full
/// profile (GET `/customer/me`) is the auth feature's `Me`.
class UpdatedProfile {
  const UpdatedProfile({
    required this.id,
    required this.phone,
    required this.fullName,
    this.email,
    this.preferredLanguage,
  });

  final String id;
  final String phone;
  final String fullName;
  final String? email;
  final String? preferredLanguage; // 'EN' | 'UR'

  factory UpdatedProfile.fromJson(Map<String, dynamic> j) => UpdatedProfile(
        id: j['id'] as String,
        phone: j['phone'] as String? ?? '',
        fullName: capitalizeName(j['fullName'] as String? ?? ''),
        email: j['email'] as String?,
        preferredLanguage: j['preferredLanguage'] as String?,
      );
}

/// `POST /customer/me/photo` response — the stored key and a delivery URL.
/// The URL is ignored by the UI (it refetches `/customer/me`), but keeping it
/// here means a future screen can render the photo without a second request.
class ProfilePhoto {
  const ProfilePhoto({required this.photoKey, required this.photoUrl});

  final String photoKey;
  final String photoUrl;

  factory ProfilePhoto.fromJson(Map<String, dynamic> j) => ProfilePhoto(
        photoKey: j['photoKey'] as String? ?? '',
        photoUrl: j['photoUrl'] as String? ?? '',
      );
}

/// PATCH `/customer/me` body. Fields optional (`UpdateProfileInput`).
class UpdateProfileInput {
  const UpdateProfileInput({
    this.fullName,
    this.email,
    this.preferredLanguage,
  });

  final String? fullName;
  final String? email;
  final String? preferredLanguage; // 'EN' | 'UR'

  Map<String, dynamic> toJson() => {
        if (fullName != null) 'fullName': fullName,
        if (email != null) 'email': email,
        if (preferredLanguage != null) 'preferredLanguage': preferredLanguage,
      };
}
