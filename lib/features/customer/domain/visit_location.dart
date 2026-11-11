/// A single live GPS fix for a caregiver's EN_ROUTE leg, with a derived ETA.
///
/// Mirrors the backend `VisitLocationFix` payload (contract §4):
/// `{ visitId, lat, lng, at, etaMinutes, estimate? }`. It arrives both over the
/// socket (`visit.location` event, customer-only) and from
/// `GET /customer/visits/:id/location`.
///
/// [etaMinutes] is derived server-side (never a stored column) and may be null
/// when it cannot be computed. [estimate] is true only for the ambient or
/// default fallbacks and absent (→ false) for a real streamed fix.
class VisitLocationFix {
  const VisitLocationFix({
    required this.visitId,
    required this.lat,
    required this.lng,
    required this.at,
    this.etaMinutes,
    this.estimate = false,
  });

  final String visitId;
  final double lat;
  final double lng;
  final DateTime at;
  final int? etaMinutes;
  final bool estimate;

  factory VisitLocationFix.fromJson(Map<String, dynamic> j) => VisitLocationFix(
        visitId: j['visitId'] as String? ?? '',
        lat: (j['lat'] as num?)?.toDouble() ?? 0,
        lng: (j['lng'] as num?)?.toDouble() ?? 0,
        at: DateTime.tryParse(j['at'] as String? ?? '')?.toLocal() ??
            DateTime.now(),
        etaMinutes: (j['etaMinutes'] as num?)?.toInt(),
        estimate: j['estimate'] as bool? ?? false,
      );
}
