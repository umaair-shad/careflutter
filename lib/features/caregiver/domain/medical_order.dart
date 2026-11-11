/// A prescribed medicine line (`Medicine` in caregiver.ts).
class Medicine {
  const Medicine({
    required this.name,
    this.dosage,
    this.frequency,
    this.duration,
    this.instructions,
  });

  final String name;
  final String? dosage;
  final String? frequency;
  final String? duration;
  final String? instructions;

  factory Medicine.fromJson(Map<String, dynamic> j) => Medicine(
        name: j['name'] as String,
        dosage: j['dosage'] as String?,
        frequency: j['frequency'] as String?,
        duration: j['duration'] as String?,
        instructions: j['instructions'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        if (dosage != null) 'dosage': dosage,
        if (frequency != null) 'frequency': frequency,
        if (duration != null) 'duration': duration,
        if (instructions != null) 'instructions': instructions,
      };
}

/// A requested lab test (`LabTest`).
class LabTest {
  const LabTest({required this.name, this.instructions});

  final String name;
  final String? instructions;

  factory LabTest.fromJson(Map<String, dynamic> j) => LabTest(
        name: j['name'] as String,
        instructions: j['instructions'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        if (instructions != null) 'instructions': instructions,
      };
}

/// A doctor's structured record for a visit (`MedicalOrder`).
class MedicalOrder {
  const MedicalOrder({
    required this.id,
    required this.visitId,
    required this.doctorId,
    required this.patientId,
    required this.diagnosis,
    required this.medicines,
    required this.labTests,
    required this.createdAt,
  });

  final String id;
  final String visitId;
  final String doctorId;
  final String patientId;
  final String? diagnosis;
  final List<Medicine> medicines;
  final List<LabTest> labTests;
  final String createdAt;

  factory MedicalOrder.fromJson(Map<String, dynamic> j) => MedicalOrder(
        id: j['id'] as String,
        visitId: j['visitId'] as String,
        doctorId: j['doctorId'] as String,
        patientId: j['patientId'] as String,
        diagnosis: j['diagnosis'] as String?,
        medicines: ((j['medicines'] as List<dynamic>?) ?? const [])
            .map((e) => Medicine.fromJson(e as Map<String, dynamic>))
            .toList(),
        labTests: ((j['labTests'] as List<dynamic>?) ?? const [])
            .map((e) => LabTest.fromJson(e as Map<String, dynamic>))
            .toList(),
        createdAt: j['createdAt'] as String,
      );
}

/// POST /caregiver/visits/:visitId/medical-orders body (`CreateMedicalOrderInput`).
class CreateMedicalOrderInput {
  const CreateMedicalOrderInput({this.diagnosis, this.medicines, this.labTests});

  final String? diagnosis;
  final List<Medicine>? medicines;
  final List<LabTest>? labTests;

  Map<String, dynamic> toJson() => {
        if (diagnosis != null) 'diagnosis': diagnosis,
        if (medicines != null)
          'medicines': medicines!.map((m) => m.toJson()).toList(),
        if (labTests != null)
          'labTests': labTests!.map((t) => t.toJson()).toList(),
      };
}
