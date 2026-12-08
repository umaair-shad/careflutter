/// Lightweight domain models for doctor-only video teleconsultations.
class TeleconsultSlot {
  const TeleconsultSlot({required this.startAt, required this.endAt});

  final String startAt;
  final String endAt;

  factory TeleconsultSlot.fromJson(Map<String, dynamic> j) => TeleconsultSlot(
        startAt: j['startAt'] as String? ?? '',
        endAt: j['endAt'] as String? ?? '',
      );
}

class TeleconsultDoctor {
  const TeleconsultDoctor({
    required this.id,
    required this.fullName,
    required this.teleconsultRate,
    required this.teleconsultDurationMin,
    required this.teleconsultAvailableNow,
    required this.upcomingSlots,
  });

  final String id;
  final String fullName;
  final int teleconsultRate;
  final int teleconsultDurationMin;
  final bool teleconsultAvailableNow;
  final List<TeleconsultSlot> upcomingSlots;

  factory TeleconsultDoctor.fromJson(Map<String, dynamic> j) =>
      TeleconsultDoctor(
        id: j['id'] as String? ?? '',
        fullName: j['fullName'] as String? ?? 'Doctor',
        teleconsultRate: (j['teleconsultRate'] as num?)?.toInt() ?? 0,
        teleconsultDurationMin:
            (j['teleconsultDurationMin'] as num?)?.toInt() ?? 20,
        teleconsultAvailableNow: j['teleconsultAvailableNow'] as bool? ?? false,
        upcomingSlots: ((j['upcomingSlots'] as List<dynamic>?) ?? const [])
            .map((e) => TeleconsultSlot.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class TeleconsultationSummary {
  const TeleconsultationSummary({
    required this.id,
    required this.doctorId,
    required this.mode,
    required this.status,
    required this.rateSnapshot,
    required this.createdAt,
    this.scheduledStartAt,
  });

  final String id;
  final String doctorId;
  final String mode;
  final String status;
  final int rateSnapshot;
  final String createdAt;
  final String? scheduledStartAt;

  factory TeleconsultationSummary.fromJson(Map<String, dynamic> j) =>
      TeleconsultationSummary(
        id: j['id'] as String? ?? '',
        doctorId: j['doctorId'] as String? ?? '',
        mode: j['mode'] as String? ?? 'SCHEDULED',
        status: j['status'] as String? ?? 'REQUESTED',
        rateSnapshot: (j['rateSnapshot'] as num?)?.toInt() ?? 0,
        createdAt: j['createdAt'] as String? ?? '',
        scheduledStartAt: j['scheduledStartAt'] as String?,
      );
}

class CreateTeleconsultationResult {
  const CreateTeleconsultationResult({
    required this.teleconsultation,
    this.gatewayMode,
    this.checkoutUrl,
    this.hostedFields,
  });

  final TeleconsultationSummary teleconsultation;
  final String? gatewayMode;
  final String? checkoutUrl;
  final Map<String, String>? hostedFields;

  factory CreateTeleconsultationResult.fromJson(Map<String, dynamic> j) {
    final rawFields = j['hostedFields'] as Map<String, dynamic>?;
    return CreateTeleconsultationResult(
      teleconsultation: TeleconsultationSummary.fromJson(
        (j['teleconsultation'] as Map<String, dynamic>?) ?? const {},
      ),
      gatewayMode: j['gatewayMode'] as String?,
      checkoutUrl: j['checkoutUrl'] as String?,
      hostedFields: rawFields?.map((k, v) => MapEntry(k, v?.toString() ?? '')),
    );
  }
}
