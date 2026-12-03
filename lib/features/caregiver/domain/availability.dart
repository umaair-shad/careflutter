/// PUT /caregiver/available-now response.
class AvailableNowStatus {
  const AvailableNowStatus({
    required this.acceptingImmediate,
    required this.availableNow,
    required this.locationUpdatedAt,
  });

  final bool acceptingImmediate;
  final bool availableNow;
  final String? locationUpdatedAt;

  factory AvailableNowStatus.fromJson(Map<String, dynamic> j) =>
      AvailableNowStatus(
        acceptingImmediate: j['acceptingImmediate'] as bool? ?? false,
        availableNow: j['availableNow'] as bool? ?? false,
        locationUpdatedAt: j['locationUpdatedAt'] as String?,
      );
}
