import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_error.dart';
import '../../caregiver/data/caregiver_providers.dart';
import '../../customer/data/customer_providers.dart';
import '../domain/teleconsult_models.dart';

/// Shared HTTP client for `/teleconsultations/*` and `/caregiver/teleconsult/*`,
/// mirroring `careSath/frontend/src/shared/api/teleconsultations.ts`.
class TeleconsultApi {
  TeleconsultApi(this._dio);
  final Dio _dio;

  Future<T> _call<T>(Future<Response<dynamic>> Function() fn,
      T Function(dynamic) parse) async {
    try {
      final res = await fn();
      return parse(res.data);
    } on DioException catch (e) {
      if (e.error is ApiError) throw e.error as ApiError;
      final data = e.response?.data;
      final msg = data is Map && data['message'] != null
          ? (data['message'] is List
              ? (data['message'] as List).join(', ')
              : data['message'].toString())
          : (e.message ?? kNetworkErrorMessage);
      throw ApiError(e.response?.statusCode ?? 0, msg);
    }
  }

  String prescriptionUrl(String id) {
    final base = _dio.options.baseUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base/teleconsultations/$id/prescription';
  }

  Future<List<TeleconsultDetail>> list({String? status, int limit = 30}) =>
      _call(
        () => _dio.get(
          '/teleconsultations',
          queryParameters: {
            'status': ?status,
            'limit': limit,
          },
        ),
        (d) => ((d as Map<String, dynamic>)['items'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TeleconsultDetail.fromJson)
            .toList(growable: false),
      );

  Future<TeleconsultDetail> getById(String id) => _call(
        () => _dio.get('/teleconsultations/$id'),
        (d) => TeleconsultDetail.fromJson(d as Map<String, dynamic>),
      );

  Future<TeleconsultDetail> accept(String id) => _call(
        () => _dio.post('/teleconsultations/$id/accept', data: const {}),
        (d) => TeleconsultDetail.fromJson(d as Map<String, dynamic>),
      );

  Future<TeleconsultDetail> decline(String id, {String? reason}) => _call(
        () => _dio.post(
          '/teleconsultations/$id/decline',
          data: {if (reason != null && reason.isNotEmpty) 'reason': reason},
        ),
        (d) => TeleconsultDetail.fromJson(d as Map<String, dynamic>),
      );

  Future<TeleconsultDetail> cancel(String id, {String? reason}) => _call(
        () => _dio.post(
          '/teleconsultations/$id/cancel',
          data: {if (reason != null && reason.isNotEmpty) 'reason': reason},
        ),
        (d) => TeleconsultDetail.fromJson(d as Map<String, dynamic>),
      );

  Future<Map<String, dynamic>> getVideoToken(String id) => _call(
        () => _dio.post('/teleconsultations/$id/video-token', data: const {}),
        (d) => Map<String, dynamic>.from(d as Map),
      );

  Future<TeleconsultDetail> endCall(String id) => _call(
        () => _dio.post('/teleconsultations/$id/end-call', data: const {}),
        (d) => TeleconsultDetail.fromJson(d as Map<String, dynamic>),
      );

  Future<TeleconsultDetail> submitClinicalRecord(
    String id, {
    String? chiefComplaint,
    required String assessment,
    required String notes,
    List<TeleconsultMedicine> medicines = const [],
    List<TeleconsultLabTest> labTests = const [],
    int? followUpDays,
    required bool escalatedInPerson,
    required int callQualityRating,
    required String outcome,
    required bool safetyFlag,
    String? safetyNote,
    required bool confirmedAppropriate,
  }) =>
      _call(
        () => _dio.post(
          '/teleconsultations/$id/clinical-record',
          data: {
            'chiefComplaint': ?chiefComplaint,
            'assessment': assessment,
            'notes': notes,
            'medicines': medicines.map((m) => m.toJson()).toList(),
            'labTests': labTests.map((t) => t.toJson()).toList(),
            'followUpDays': ?followUpDays,
            'escalatedInPerson': escalatedInPerson,
            'callQualityRating': callQualityRating,
            'outcome': outcome,
            'safetyFlag': safetyFlag,
            if (safetyNote != null && safetyNote.isNotEmpty)
              'safetyNote': safetyNote,
            'confirmedAppropriate': confirmedAppropriate,
          },
        ),
        (d) => TeleconsultDetail.fromJson(d as Map<String, dynamic>),
      );

  Future<TeleconsultDetail> addAddendum(String id, {required String content}) =>
      _call(
        () => _dio.post(
          '/teleconsultations/$id/clinical-record/addendums',
          data: {'content': content},
        ),
        (d) => TeleconsultDetail.fromJson(d as Map<String, dynamic>),
      );

  Future<TeleconsultDetail> submitReview(
    String id, {
    required int overallRating,
    required int clarityRating,
    required int callQualityRating,
    required bool receivedPrescription,
    String? comment,
  }) =>
      _call(
        () => _dio.post(
          '/teleconsultations/$id/review',
          data: {
            'overallRating': overallRating,
            'clarityRating': clarityRating,
            'callQualityRating': callQualityRating,
            'receivedPrescription': receivedPrescription,
            if (comment != null && comment.isNotEmpty) 'comment': comment,
          },
        ),
        (d) => TeleconsultDetail.fromJson(d as Map<String, dynamic>),
      );

  Future<List<TeleconsultChatMessage>> listMessages(String id) => _call(
        () => _dio.get('/teleconsultations/$id/messages'),
        (d) => ((d as Map<String, dynamic>)['items'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TeleconsultChatMessage.fromJson)
            .toList(growable: false),
      );

  Future<TeleconsultChatMessage> sendMessage(String id, String body) => _call(
        () => _dio.post(
          '/teleconsultations/$id/messages',
          data: {'body': body},
        ),
        (d) => TeleconsultChatMessage.fromJson(d as Map<String, dynamic>),
      );

  // ---- Doctor-only controls ----

  Future<Map<String, dynamic>> updateAvailability({
    bool? acceptingTeleconsult,
    int? teleconsultRate,
    int? teleconsultDurationMin,
  }) =>
      _call(
        () => _dio.patch(
          '/caregiver/teleconsult/availability',
          data: {
            'acceptingTeleconsult': ?acceptingTeleconsult,
            'teleconsultRate': ?teleconsultRate,
            'teleconsultDurationMin': ?teleconsultDurationMin,
          },
        ),
        (d) => Map<String, dynamic>.from(d as Map),
      );

  Future<void> heartbeat() => _call(
        () => _dio.post('/caregiver/teleconsult/heartbeat', data: const {}),
        (_) {},
      );

  Future<List<DoctorTeleconsultWeeklySlot>> getSlots() => _call(
        () => _dio.get('/caregiver/teleconsult/slots'),
        (d) => ((d as Map<String, dynamic>)['items'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DoctorTeleconsultWeeklySlot.fromJson)
            .toList(growable: false),
      );

  Future<List<DoctorTeleconsultWeeklySlot>> saveSlots(
          List<DoctorTeleconsultWeeklySlot> slots) =>
      _call(
        () => _dio.put(
          '/caregiver/teleconsult/slots',
          data: {'slots': slots.map((s) => s.toJson()).toList()},
        ),
        (d) => ((d as Map<String, dynamic>)['items'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DoctorTeleconsultWeeklySlot.fromJson)
            .toList(growable: false),
      );
}

final customerTeleconsultApiProvider = Provider<TeleconsultApi>(
  (ref) => TeleconsultApi(ref.read(customerDioProvider)),
);

final caregiverTeleconsultApiProvider = Provider<TeleconsultApi>(
  (ref) => TeleconsultApi(ref.read(caregiverDioProvider)),
);
