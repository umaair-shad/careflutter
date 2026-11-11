/// A dispute raised by or against the current user (`DisputeRow`).
class DisputeRow {
  const DisputeRow({
    required this.id,
    required this.visitId,
    required this.raisedById,
    required this.againstUserId,
    required this.description,
    required this.status,
    this.resolutionNote,
    this.resolvedById,
    this.resolvedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String visitId;
  final String raisedById;
  final String againstUserId;
  final String description;
  final String status; // DisputeStatus: 'OPEN' | 'RESOLVED'
  final String? resolutionNote;
  final String? resolvedById;
  final String? resolvedAt;
  final String createdAt;
  final String updatedAt;

  factory DisputeRow.fromJson(Map<String, dynamic> j) => DisputeRow(
        id: j['id'] as String,
        visitId: j['visitId'] as String? ?? '',
        raisedById: j['raisedById'] as String? ?? '',
        againstUserId: j['againstUserId'] as String? ?? '',
        description: j['description'] as String? ?? '',
        status: j['status'] as String,
        resolutionNote: j['resolutionNote'] as String?,
        resolvedById: j['resolvedById'] as String?,
        resolvedAt: j['resolvedAt'] as String?,
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}
