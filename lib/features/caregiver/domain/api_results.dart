/// Small response wrappers for endpoints that return an ad-hoc JSON object.
library;

/// A short-lived signed URL (`{ url }`) — document / photo download links.
class SignedUrl {
  const SignedUrl(this.url);
  final String url;

  factory SignedUrl.fromJson(Map<String, dynamic> j) =>
      SignedUrl(j['url'] as String);
}

/// A prescription download link (`{ url, mimeType }`).
class PrescriptionUrl {
  const PrescriptionUrl({required this.url, required this.mimeType});
  final String url;
  final String mimeType;

  factory PrescriptionUrl.fromJson(Map<String, dynamic> j) => PrescriptionUrl(
        url: j['url'] as String,
        mimeType: j['mimeType'] as String,
      );
}

/// The result of requesting a check-in OTP (`{ ttlSeconds, sentTo }`).
class CheckInOtpResult {
  const CheckInOtpResult({required this.ttlSeconds, required this.sentTo});
  final int ttlSeconds;
  final String sentTo;

  factory CheckInOtpResult.fromJson(Map<String, dynamic> j) => CheckInOtpResult(
        ttlSeconds: j['ttlSeconds'] as int,
        sentTo: j['sentTo'] as String,
      );
}

/// The `{ photoKey }` returned after a profile photo upload.
class PhotoUploadResult {
  const PhotoUploadResult(this.photoKey);
  final String photoKey;

  factory PhotoUploadResult.fromJson(Map<String, dynamic> j) =>
      PhotoUploadResult(j['photoKey'] as String);
}
