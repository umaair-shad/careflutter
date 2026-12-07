// Full domain models for Doctor Video Teleconsultations, mirroring
// `careSath/frontend/src/shared/teleconsult-types.ts`.

class TeleconsultMedicine {
  const TeleconsultMedicine({
    required this.name,
    required this.dosage,
    required this.frequency,
    this.durationDays,
    this.instructions,
  });

  final String name;
  final String dosage;
  final String frequency;
  final int? durationDays;
  final String? instructions;

  factory TeleconsultMedicine.fromJson(Map<String, dynamic> j) =>
      TeleconsultMedicine(
        name: j['name'] as String? ?? '',
        dosage: j['dosage'] as String? ?? '',
        frequency: j['frequency'] as String? ?? '',
        durationDays: (j['durationDays'] as num?)?.toInt(),
        instructions: j['instructions'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'dosage': dosage,
        'frequency': frequency,
        if (durationDays != null) 'durationDays': durationDays,
        if (instructions != null && instructions!.isNotEmpty)
          'instructions': instructions,
      };
}

class TeleconsultLabTest {
  const TeleconsultLabTest({required this.name, this.instructions});

  final String name;
  final String? instructions;

  factory TeleconsultLabTest.fromJson(Map<String, dynamic> j) =>
      TeleconsultLabTest(
        name: j['name'] as String? ?? '',
        instructions: j['instructions'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        if (instructions != null && instructions!.isNotEmpty)
          'instructions': instructions,
      };
}

class TeleconsultAddendum {
  const TeleconsultAddendum({
    required this.id,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String content;
  final String createdAt;

  factory TeleconsultAddendum.fromJson(Map<String, dynamic> j) =>
      TeleconsultAddendum(
        id: j['id'] as String? ?? '',
        content: j['content'] as String? ?? '',
        createdAt: j['createdAt'] as String? ?? '',
      );
}

class TeleconsultClinicalRecord {
  const TeleconsultClinicalRecord({
    required this.id,
    required this.chiefComplaint,
    required this.assessment,
    required this.notes,
    required this.medicines,
    required this.labTests,
    this.followUpDays,
    required this.escalatedInPerson,
    required this.lockedAt,
    required this.addendums,
  });

  final String id;
  final String chiefComplaint;
  final String assessment;
  final String notes;
  final List<TeleconsultMedicine> medicines;
  final List<TeleconsultLabTest> labTests;
  final int? followUpDays;
  final bool escalatedInPerson;
  final String lockedAt;
  final List<TeleconsultAddendum> addendums;

  factory TeleconsultClinicalRecord.fromJson(Map<String, dynamic> j) =>
      TeleconsultClinicalRecord(
        id: j['id'] as String? ?? '',
        chiefComplaint: j['chiefComplaint'] as String? ?? '',
        assessment: j['assessment'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        medicines: ((j['medicines'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TeleconsultMedicine.fromJson)
            .toList(growable: false),
        labTests: ((j['labTests'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TeleconsultLabTest.fromJson)
            .toList(growable: false),
        followUpDays: (j['followUpDays'] as num?)?.toInt(),
        escalatedInPerson: j['escalatedInPerson'] as bool? ?? false,
        lockedAt: j['lockedAt'] as String? ?? '',
        addendums: ((j['addendums'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TeleconsultAddendum.fromJson)
            .toList(growable: false),
      );
}

class TeleconsultCustomerReview {
  const TeleconsultCustomerReview({
    required this.overallRating,
    required this.clarityRating,
    required this.callQualityRating,
    required this.receivedPrescription,
    this.comment,
  });

  final int overallRating;
  final int clarityRating;
  final int callQualityRating;
  final bool receivedPrescription;
  final String? comment;

  factory TeleconsultCustomerReview.fromJson(Map<String, dynamic> j) =>
      TeleconsultCustomerReview(
        overallRating: (j['overallRating'] as num?)?.toInt() ?? 5,
        clarityRating: (j['clarityRating'] as num?)?.toInt() ?? 5,
        callQualityRating: (j['callQualityRating'] as num?)?.toInt() ?? 5,
        receivedPrescription: j['receivedPrescription'] as bool? ?? true,
        comment: j['comment'] as String?,
      );
}

class TeleconsultChatMessage {
  const TeleconsultChatMessage({
    required this.id,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.senderName,
    this.senderRole,
  });

  final String id;
  final String senderId;
  final String body;
  final String createdAt;
  final String? senderName;
  final String? senderRole;

  factory TeleconsultChatMessage.fromJson(Map<String, dynamic> j) {
    final sender = j['sender'] as Map<String, dynamic>?;
    return TeleconsultChatMessage(
      id: j['id'] as String? ?? '',
      senderId: j['senderId'] as String? ?? '',
      body: j['body'] as String? ?? '',
      createdAt: j['createdAt'] as String? ?? '',
      senderName: sender?['fullName'] as String?,
      senderRole: sender?['role'] as String?,
    );
  }
}

class DoctorTeleconsultWeeklySlot {
  const DoctorTeleconsultWeeklySlot({
    this.id,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.slotMinutes = 20,
    this.active = true,
  });

  final String? id;
  final int dayOfWeek; // 1 = Mon .. 7 = Sun
  final String startTime; // HH:mm
  final String endTime; // HH:mm
  final int slotMinutes;
  final bool active;

  factory DoctorTeleconsultWeeklySlot.fromJson(Map<String, dynamic> j) =>
      DoctorTeleconsultWeeklySlot(
        id: j['id'] as String?,
        dayOfWeek: (j['dayOfWeek'] as num?)?.toInt() ?? 1,
        startTime: j['startTime'] as String? ?? '10:00',
        endTime: j['endTime'] as String? ?? '14:00',
        slotMinutes: (j['slotMinutes'] as num?)?.toInt() ?? 20,
        active: j['active'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'dayOfWeek': dayOfWeek,
        'startTime': startTime,
        'endTime': endTime,
        'slotMinutes': slotMinutes,
        'active': active,
      };
}

class TeleconsultDetail {
  const TeleconsultDetail({
    required this.id,
    required this.customerId,
    required this.doctorId,
    required this.doctorUserId,
    required this.doctorNameSnapshot,
    required this.doctorLicenseSnapshot,
    required this.patientName,
    this.patientMedicalContext,
    required this.mode,
    required this.status,
    required this.rateSnapshot,
    required this.durationMinutes,
    required this.scheduledStartAt,
    required this.chiefComplaint,
    required this.callLogsCount,
    this.clinicalRecord,
    this.customerReview,
    required this.createdAt,
  });

  final String id;
  final String customerId;
  final String doctorId;
  final String doctorUserId;
  final String doctorNameSnapshot;
  final String doctorLicenseSnapshot;
  final String patientName;
  final String? patientMedicalContext;
  final String mode;
  final String status;
  final int rateSnapshot;
  final int durationMinutes;
  final String scheduledStartAt;
  final String chiefComplaint;
  final int callLogsCount;
  final TeleconsultClinicalRecord? clinicalRecord;
  final TeleconsultCustomerReview? customerReview;
  final String createdAt;

  String get formattedDoctorName {
    final trimmed = doctorNameSnapshot.trim();
    if (trimmed.isEmpty) return 'Dr.';
    return RegExp(r'^dr\.?\s+', caseSensitive: false).hasMatch(trimmed)
        ? trimmed
        : 'Dr. $trimmed';
  }

  factory TeleconsultDetail.fromJson(Map<String, dynamic> j) {
    final doctor = j['doctor'] as Map<String, dynamic>?;
    final patient = j['patient'] as Map<String, dynamic>?;
    final clinical = j['clinicalRecord'] as Map<String, dynamic>?;
    final review = j['customerReview'] as Map<String, dynamic>?;
    final logs = j['callLogs'] as List?;
    return TeleconsultDetail(
      id: j['id'] as String? ?? '',
      customerId: j['customerId'] as String? ?? '',
      doctorId: j['doctorId'] as String? ?? '',
      doctorUserId: doctor?['userId'] as String? ?? '',
      doctorNameSnapshot: j['doctorNameSnapshot'] as String? ?? 'Doctor',
      doctorLicenseSnapshot: j['doctorLicenseSnapshot'] as String? ?? '',
      patientName: patient?['name'] as String? ?? 'Patient',
      patientMedicalContext: patient?['medicalContext'] as String?,
      mode: j['mode'] as String? ?? 'SCHEDULED',
      status: j['status'] as String? ?? 'REQUESTED',
      rateSnapshot: (j['rateSnapshot'] as num?)?.toInt() ?? 0,
      durationMinutes: (j['durationMinutes'] as num?)?.toInt() ?? 20,
      scheduledStartAt: j['scheduledStartAt'] as String? ?? '',
      chiefComplaint: j['chiefComplaint'] as String? ?? '',
      callLogsCount: logs?.length ?? 0,
      clinicalRecord: clinical != null
          ? TeleconsultClinicalRecord.fromJson(clinical)
          : null,
      customerReview: review != null
          ? TeleconsultCustomerReview.fromJson(review)
          : null,
      createdAt: j['createdAt'] as String? ?? '',
    );
  }
}
