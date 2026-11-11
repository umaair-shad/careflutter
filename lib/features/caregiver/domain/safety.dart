import 'enums.dart';

/// A safety incident row (`SafetyIncidentRow` in caregiver.ts).
class SafetyIncidentRow {
  const SafetyIncidentRow({
    required this.id,
    required this.visitId,
    required this.reportedById,
    required this.source,
    required this.description,
    required this.priority,
    required this.status,
    required this.assignedAdminId,
    required this.resolvedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? visitId;
  final String reportedById;
  final IncidentSource source;
  final String description;
  final IncidentPriority priority;
  final IncidentStatus status;
  final String? assignedAdminId;
  final String? resolvedAt;
  final String createdAt;
  final String updatedAt;

  factory SafetyIncidentRow.fromJson(Map<String, dynamic> j) =>
      SafetyIncidentRow(
        id: j['id'] as String,
        visitId: j['visitId'] as String?,
        reportedById: j['reportedById'] as String,
        source: IncidentSource.fromWire(j['source'] as String),
        description: j['description'] as String,
        priority: IncidentPriority.fromWire(j['priority'] as String),
        status: IncidentStatus.fromWire(j['status'] as String),
        assignedAdminId: j['assignedAdminId'] as String?,
        resolvedAt: j['resolvedAt'] as String?,
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}

/// POST /sos body (`SosInput`). Coordinates are typed as strings by the DTO.
class SosInput {
  const SosInput({
    required this.visitId,
    this.note,
    this.latitude,
    this.longitude,
  });

  final String visitId;
  final String? note;
  final String? latitude;
  final String? longitude;

  Map<String, dynamic> toJson() => {
        'visitId': visitId,
        if (note != null) 'note': note,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      };
}

/// POST /sos response (`SosResult`).
class SosResult {
  const SosResult({
    required this.incident,
    required this.notifiedAdmins,
    required this.notifiedContacts,
  });

  final SafetyIncidentRow incident;
  final int notifiedAdmins;
  final int notifiedContacts;

  factory SosResult.fromJson(Map<String, dynamic> j) => SosResult(
        incident:
            SafetyIncidentRow.fromJson(j['incident'] as Map<String, dynamic>),
        notifiedAdmins: j['notifiedAdmins'] as int? ?? 0,
        notifiedContacts: j['notifiedContacts'] as int? ?? 0,
      );
}

/// A dispute row (`DisputeRow` in caregiver.ts).
class DisputeRow {
  const DisputeRow({
    required this.id,
    required this.visitId,
    required this.raisedById,
    required this.againstUserId,
    required this.description,
    required this.status,
    required this.resolutionNote,
    required this.resolvedById,
    required this.resolvedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String visitId;
  final String raisedById;
  final String againstUserId;
  final String description;
  final DisputeStatus status;
  final String? resolutionNote;
  final String? resolvedById;
  final String? resolvedAt;
  final String createdAt;
  final String updatedAt;

  factory DisputeRow.fromJson(Map<String, dynamic> j) => DisputeRow(
        id: j['id'] as String,
        visitId: j['visitId'] as String,
        raisedById: j['raisedById'] as String,
        againstUserId: j['againstUserId'] as String,
        description: j['description'] as String,
        status: DisputeStatus.fromWire(j['status'] as String),
        resolutionNote: j['resolutionNote'] as String?,
        resolvedById: j['resolvedById'] as String?,
        resolvedAt: j['resolvedAt'] as String?,
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}
