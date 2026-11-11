/// POST `/customer/bookings/:id/prescriptions` response: the stored file's
/// metadata.
class UploadedPrescription {
  const UploadedPrescription({
    required this.id,
    required this.bookingId,
    required this.mimeType,
    required this.sizeBytes,
    required this.createdAt,
  });

  final String id;
  final String bookingId;
  final String mimeType;
  final int sizeBytes;
  final String createdAt;

  factory UploadedPrescription.fromJson(Map<String, dynamic> j) =>
      UploadedPrescription(
        id: j['id'] as String,
        bookingId: j['bookingId'] as String? ?? '',
        mimeType: j['mimeType'] as String? ?? '',
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        createdAt: j['createdAt'] as String? ?? '',
      );
}

/// A short-lived link to a stored document (`{ url, mimeType }`), e.g. GET
/// `/customer/bookings/:id/prescriptions/:documentId` (`DocumentUrl`).
class DocumentUrl {
  const DocumentUrl({required this.url, required this.mimeType});

  final String url;
  final String mimeType;

  factory DocumentUrl.fromJson(Map<String, dynamic> j) => DocumentUrl(
        url: j['url'] as String? ?? '',
        mimeType: j['mimeType'] as String? ?? '',
      );
}
