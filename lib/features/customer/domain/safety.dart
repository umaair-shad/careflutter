/// A safety incident row (`SafetyIncidentRow`), returned from a visit safety
/// report and embedded in an [SosResult].
class SafetyIncidentRow {
  const SafetyIncidentRow({
    required this.id,
    this.visitId,
    required this.reportedById,
    required this.source,
    required this.description,
    required this.priority,
    required this.status,
    this.assignedAdminId,
    this.resolvedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? visitId;
  final String reportedById;
  final String source; // IncidentSource
  final String description;
  final String priority; // IncidentPriority
  final String status; // IncidentStatus
  final String? assignedAdminId;
  final String? resolvedAt;
  final String createdAt;
  final String updatedAt;

  factory SafetyIncidentRow.fromJson(Map<String, dynamic> j) =>
      SafetyIncidentRow(
        id: j['id'] as String,
        visitId: j['visitId'] as String?,
        reportedById: j['reportedById'] as String? ?? '',
        source: j['source'] as String,
        description: j['description'] as String? ?? '',
        priority: j['priority'] as String,
        status: j['status'] as String,
        assignedAdminId: j['assignedAdminId'] as String?,
        resolvedAt: j['resolvedAt'] as String?,
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}

/// POST `/sos` response (`SosResult`): the created incident plus who was
/// notified.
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
        notifiedAdmins: (j['notifiedAdmins'] as num?)?.toInt() ?? 0,
        notifiedContacts: (j['notifiedContacts'] as num?)?.toInt() ?? 0,
      );
}
