/// A weekly availability rule (`AvailabilityRule` in caregiver.ts).
class AvailabilityRule {
  const AvailabilityRule({
    required this.id,
    required this.caregiverId,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
  });

  final String id;
  final String caregiverId;

  /// 0 = Sunday … 6 = Saturday.
  final int dayOfWeek;
  final String startTime;
  final String endTime;

  factory AvailabilityRule.fromJson(Map<String, dynamic> j) => AvailabilityRule(
        id: j['id'] as String,
        caregiverId: j['caregiverId'] as String,
        dayOfWeek: j['dayOfWeek'] as int,
        startTime: j['startTime'] as String,
        endTime: j['endTime'] as String,
      );
}

/// A blocked-out date range (`AvailabilityBlock` in caregiver.ts).
class AvailabilityBlock {
  const AvailabilityBlock({
    required this.id,
    required this.caregiverId,
    required this.startDate,
    required this.endDate,
    required this.reason,
    required this.createdAt,
  });

  final String id;
  final String caregiverId;
  final String startDate;
  final String endDate;
  final String? reason;
  final String createdAt;

  factory AvailabilityBlock.fromJson(Map<String, dynamic> j) =>
      AvailabilityBlock(
        id: j['id'] as String,
        caregiverId: j['caregiverId'] as String,
        startDate: j['startDate'] as String,
        endDate: j['endDate'] as String,
        reason: j['reason'] as String?,
        createdAt: j['createdAt'] as String,
      );
}

/// GET /caregiver/availability (`Availability` in caregiver.ts).
class Availability {
  const Availability({required this.rules, required this.blocks});

  final List<AvailabilityRule> rules;

  /// Only blocks that haven't ended.
  final List<AvailabilityBlock> blocks;

  factory Availability.fromJson(Map<String, dynamic> j) => Availability(
        rules: ((j['rules'] as List<dynamic>?) ?? const [])
            .map((e) => AvailabilityRule.fromJson(e as Map<String, dynamic>))
            .toList(),
        blocks: ((j['blocks'] as List<dynamic>?) ?? const [])
            .map((e) => AvailabilityBlock.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// PUT /caregiver/availability item (`AvailabilityRuleInput`).
class AvailabilityRuleInput {
  const AvailabilityRuleInput({
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
  });

  final int dayOfWeek;
  final String startTime;
  final String endTime;

  Map<String, dynamic> toJson() => {
        'dayOfWeek': dayOfWeek,
        'startTime': startTime,
        'endTime': endTime,
      };
}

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
