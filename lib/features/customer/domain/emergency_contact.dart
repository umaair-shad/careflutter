/// An SOS escalation contact (`EmergencyContact`).
///
/// Mirrors the backend `EmergencyContact` model (`GET/POST/DELETE
/// /customer/emergency-contacts`). The backend persists only `name` and
/// `phone`; a relationship, when captured, is folded into the display name
/// (its own example is `"Hamza Khan (spouse)"`). [relationship] is kept as an
/// optional field for forward-compatibility and is parsed defensively — it is
/// `null` for the current backend.
class EmergencyContact {
  const EmergencyContact({
    required this.id,
    required this.name,
    required this.phone,
    this.userId = '',
    this.relationship,
    this.createdAt = '',
    this.updatedAt = '',
  });

  final String id;
  final String name;
  final String phone;
  final String userId;
  final String? relationship;
  final String createdAt;
  final String updatedAt;

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        userId: j['userId'] as String? ?? '',
        relationship: (j['relationship'] as String?)?.trim().isEmpty ?? true
            ? null
            : (j['relationship'] as String).trim(),
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}
