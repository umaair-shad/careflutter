import 'customer_enums.dart';

/// A patient the customer manages (`PatientProfile` in caregiver.ts).
/// `medicalContext` is decrypted only for the owner / assigned caregiver.
class PatientProfile {
  const PatientProfile({
    required this.id,
    required this.ownerUserId,
    required this.name,
    required this.relationship,
    this.dateOfBirth,
    this.gender,
    this.medicalContext,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerUserId;
  final String name;
  final String relationship; // 'SELF' | 'FAMILY_MEMBER'
  final String? dateOfBirth;
  final String? gender;
  final String? medicalContext;
  final String createdAt;
  final String updatedAt;

  factory PatientProfile.fromJson(Map<String, dynamic> j) => PatientProfile(
        id: j['id'] as String,
        ownerUserId: j['ownerUserId'] as String? ?? '',
        name: j['name'] as String? ?? '',
        relationship: j['relationship'] as String? ?? 'SELF',
        dateOfBirth: j['dateOfBirth'] as String?,
        gender: j['gender'] as String?,
        medicalContext: j['medicalContext'] as String?,
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}

/// POST/PATCH `/customer/patients` body (`PatientInput`). All fields optional
/// on update; `name` is required on create.
class PatientInput {
  const PatientInput({
    required this.name,
    this.relationship,
    this.dateOfBirth,
    this.gender,
    this.medicalContext,
  });

  final String name;
  final PatientRelation? relationship;

  /// YYYY-MM-DD.
  final String? dateOfBirth;
  final String? gender;
  final String? medicalContext;

  Map<String, dynamic> toJson() => {
        'name': name,
        if (relationship != null) 'relationship': relationship!.wire,
        if (dateOfBirth != null) 'dateOfBirth': dateOfBirth,
        if (gender != null) 'gender': gender,
        if (medicalContext != null) 'medicalContext': medicalContext,
      };
}

/// An SOS escalation contact (`EmergencyContact`).
class EmergencyContact {
  const EmergencyContact({
    required this.id,
    required this.userId,
    required this.name,
    required this.phone,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;
  final String name;
  final String phone;
  final String createdAt;
  final String updatedAt;

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
        id: j['id'] as String,
        userId: j['userId'] as String? ?? '',
        name: j['name'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}
