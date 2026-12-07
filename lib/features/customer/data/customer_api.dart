import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_error.dart';
import '../../auth/domain/me.dart';
import '../../settings/domain/notification_prefs.dart';
import '../domain/address.dart';
import '../domain/booking.dart';
import '../domain/care_request.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import '../domain/dispute.dart';
import '../domain/documents.dart';
import '../domain/medical_order.dart';
import '../domain/notification.dart';
import '../domain/pagination.dart';
import '../domain/patient.dart';
import '../domain/payment.dart';
import '../domain/profile.dart';
import '../domain/review.dart';
import '../domain/safety.dart';
import '../domain/teleconsultation.dart';
import '../domain/visit.dart';
import '../domain/visit_location.dart';

/// Thin client over the customer-facing endpoints. Mirrors
/// `carenative/src/api/customer/api.ts`: one method per backend route, each
/// wrapped in [_call] so a [DioException] surfaces as an [ApiError] (the same
/// pattern as `AuthApi`).
///
/// Paths are relative to the Dio base URL (which already ends in `/api/v1`), so
/// they match the RN `http` client exactly. This Dio must be bound to the
/// customer session.
class CustomerApi implements NotificationPrefsApi {
  CustomerApi(this._dio);
  final Dio _dio;

  // ---- Identity ------------------------------------------------------------

  /// GET /customer/me
  Future<Me> getMe() => _call(() async {
        final res = await _dio.get<Map<String, dynamic>>('/customer/me');
        return Me.fromJson(res.data!);
      });

  /// POST /customer/me/photo (multipart: file) — JPEG/PNG/WEBP, max 10 MB.
  /// This route ships with the local web backend and may 404 on older servers.
  Future<ProfilePhoto> uploadMePhoto({
    required List<int> bytes,
    required String filename,
    required String contentType,
  }) =>
      _call(() async {
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(
            bytes,
            filename: filename,
            contentType: DioMediaType.parse(contentType),
          ),
        });
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/me/photo',
          data: form,
        );
        return ProfilePhoto.fromJson(res.data!);
      });

  /// DELETE /customer/me/photo — clears the user's profile photo.
  Future<void> removeMePhoto() =>
      _call(() => _dio.delete('/customer/me/photo'));

  /// PATCH /customer/me
  Future<UpdatedProfile> updateMe(UpdateProfileInput dto) => _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/customer/me',
          data: dto.toJson(),
        );
        return UpdatedProfile.fromJson(res.data!);
      });

  // ---- Patients ------------------------------------------------------------

  /// GET /customer/patients
  Future<List<PatientProfile>> listPatients() => _call(() async {
        final res = await _dio.get<List<dynamic>>('/customer/patients');
        return _list(res.data, PatientProfile.fromJson);
      });

  /// GET /customer/patients/:id
  Future<PatientProfile> getPatient(String id) => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/customer/patients/$id');
        return PatientProfile.fromJson(res.data!);
      });

  /// POST /customer/patients
  Future<PatientProfile> createPatient(PatientInput dto) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/patients',
          data: dto.toJson(),
        );
        return PatientProfile.fromJson(res.data!);
      });

  /// PATCH /customer/patients/:id
  Future<PatientProfile> updatePatient(String id, PatientInput dto) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/customer/patients/$id',
          data: dto.toJson(),
        );
        return PatientProfile.fromJson(res.data!);
      });

  /// DELETE /customer/patients/:id
  Future<void> removePatient(String id) =>
      _call(() => _dio.delete('/customer/patients/$id'));

  // ---- Addresses -----------------------------------------------------------

  /// GET /customer/addresses
  Future<List<Address>> listAddresses() => _call(() async {
        final res = await _dio.get<List<dynamic>>('/customer/addresses');
        return _list(res.data, Address.fromJson);
      });

  /// GET /customer/addresses/:id
  Future<Address> getAddress(String id) => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/customer/addresses/$id');
        return Address.fromJson(res.data!);
      });

  /// POST /customer/addresses
  Future<Address> createAddress(AddressInput dto) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/addresses',
          data: dto.toJson(),
        );
        return Address.fromJson(res.data!);
      });

  /// PATCH /customer/addresses/:id
  Future<Address> updateAddress(String id, AddressInput dto) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/customer/addresses/$id',
          data: dto.toJson(),
        );
        return Address.fromJson(res.data!);
      });

  /// DELETE /customer/addresses/:id
  Future<void> removeAddress(String id) =>
      _call(() => _dio.delete('/customer/addresses/$id'));

  // ---- Public caregiver directory -----------------------------------------

  /// GET /caregivers?specialty=&city=&lat=&lng=&page=&limit=
  ///
  /// `lat`/`lng` come from a real saved address; when both are present the
  /// backend applies its service-area radius filtering (as the web directory
  /// does). Omitting them keeps the plain city/specialty listing.
  Future<Paginated<CaregiverSearchItem>> searchCaregivers({
    int? page,
    int? limit,
    Specialty? specialty,
    String? city,
    double? lat,
    double? lng,
    String? date,
    String? timeWindowStart,
    String? timeWindowEnd,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/caregivers',
          queryParameters: _query({
            'page': page,
            'limit': limit,
            'specialty': specialty?.wire,
            'city': city,
            'lat': (lat != null && lng != null) ? lat : null,
            'lng': (lat != null && lng != null) ? lng : null,
            if (date != null && timeWindowStart != null && timeWindowEnd != null) ...{
              'date': date,
              'timeWindowStart': timeWindowStart,
              'timeWindowEnd': timeWindowEnd,
            },
          }),
        );
        return Paginated.fromJson(res.data!, CaregiverSearchItem.fromJson);
      });

  /// GET /caregivers/:id
  Future<PublicCaregiver> getCaregiver(String id) => _call(() async {
        final res = await _dio.get<Map<String, dynamic>>('/caregivers/$id');
        return PublicCaregiver.fromJson(res.data!);
      });

  /// GET /caregivers/nearby?lat&lng&specialty&radiusMeters — nearby-now
  /// (emergency) search. `radiusMeters` (500–100000) expands the live radar.
  Future<Paginated<NearbyCaregiver>> caregiversNearby(
    double lat,
    double lng, {
    Specialty? specialty,
    int? radiusMeters,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/caregivers/nearby',
          queryParameters: _query({
            'lat': lat,
            'lng': lng,
            'limit': 20,
            'specialty': specialty?.wire,
            'radiusMeters': radiusMeters,
          }),
        );
        return Paginated.fromJson(res.data!, NearbyCaregiver.fromJson);
      });

  /// GET /promos/quote?code=&caregiverId=&offeredRate=
  Future<PromoQuote> promoQuote(
    String code,
    String caregiverId, {
    int? offeredRate,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/promos/quote',
          queryParameters: _query({
            'code': code,
            'caregiverId': caregiverId,
            'offeredRate': offeredRate,
          }),
        );
        return PromoQuote.fromJson(res.data!);
      });

  // ---- Unified Live Care Requests -----------------------------------------

  /// GET /customer/care-requests/fee-guide
  Future<FeeGuide> feeGuide({
    required Specialty specialty,
    String? city,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/customer/care-requests/fee-guide',
          queryParameters: _query({'specialty': specialty.wire, 'city': city}),
        );
        return FeeGuide.fromJson(res.data!);
      });

  /// POST /customer/care-requests
  Future<CareRequest> createCareRequest(CreateCareRequestInput dto) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/care-requests',
          data: dto.toJson(),
        );
        return CareRequest.fromJson(res.data!);
      });

  /// GET /customer/care-requests/active
  Future<CareRequest?> getActiveCareRequest() => _call(() async {
        final res =
            await _dio.get<dynamic>('/customer/care-requests/active');
        final data = res.data;
        if (data == null || data is! Map<String, dynamic>) return null;
        return CareRequest.fromJson(data);
      });

  /// GET /customer/care-requests/:id
  Future<CareRequest> getCareRequest(String id) => _call(() async {
        final res = await _dio
            .get<Map<String, dynamic>>('/customer/care-requests/$id');
        return CareRequest.fromJson(res.data!);
      });

  /// PATCH /customer/care-requests/:id/rate
  Future<CareRequest> boostCareRequestRate(String id, int offeredRate) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/customer/care-requests/$id/rate',
          data: {'offeredRate': offeredRate},
        );
        return CareRequest.fromJson(res.data!);
      });

  /// POST /customer/care-requests/:id/cancel
  Future<void> cancelCustomerRequest(String id) => _call(
      () => _dio.post('/customer/care-requests/$id/cancel', data: {}));

  /// POST /customer/care-requests/:id/offers/:offerId/accept
  Future<AcceptOfferResult> acceptCareOffer(
    String requestId,
    String offerId,
  ) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/care-requests/$requestId/offers/$offerId/accept',
          data: {},
        );
        return AcceptOfferResult.fromJson(res.data!);
      });

  /// POST /customer/care-requests/:id/offers/:offerId/decline
  Future<void> declineCareOffer(String requestId, String offerId) => _call(
      () => _dio.post(
          '/customer/care-requests/$requestId/offers/$offerId/decline',
          data: {}));

  // ---- Bookings ------------------------------------------------------------

  /// GET /customer/bookings/active-guard
  Future<CustomerBookingGuard> activeBookingGuard() => _call(() async {
        final res = await _dio
            .get<Map<String, dynamic>>('/customer/bookings/active-guard');
        return CustomerBookingGuard.fromJson(res.data!);
      });

  /// POST /customer/bookings
  Future<BookingDetail> createBooking(CreateBookingInput dto) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/bookings',
          data: dto.toJson(),
        );
        return BookingDetail.fromJson(res.data!);
      });

  /// GET /customer/bookings?status=&page=&limit=
  Future<Paginated<CustomerBookingListItem>> listBookings({
    int? page,
    int? limit,
    BookingStatus? status,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/customer/bookings',
          queryParameters: _query({
            'page': page,
            'limit': limit,
            'status': status?.wire,
          }),
        );
        return Paginated.fromJson(
            res.data!, CustomerBookingListItem.fromJson);
      });

  /// GET /customer/bookings/:id
  Future<BookingDetail> getBooking(String id) => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/customer/bookings/$id');
        return BookingDetail.fromJson(res.data!);
      });

  /// PATCH /customer/bookings/:id/cancel
  Future<BookingDetail> cancelBooking(String id, {String? reason}) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/customer/bookings/$id/cancel',
          data: reason != null ? {'reason': reason} : <String, dynamic>{},
        );
        return BookingDetail.fromJson(res.data!);
      });

  /// PATCH /customer/bookings/:id/reschedule
  Future<Visit> rescheduleBooking(String id, RescheduleInput dto) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/customer/bookings/$id/reschedule',
          data: dto.toJson(),
        );
        return Visit.fromJson(res.data!);
      });

  /// POST /customer/bookings/:id/prescriptions (multipart: file)
  Future<UploadedPrescription> uploadPrescription(
    String id, {
    required List<int> bytes,
    required String filename,
    required String contentType,
  }) =>
      _call(() async {
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(
            bytes,
            filename: filename,
            contentType: DioMediaType.parse(contentType),
          ),
        });
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/bookings/$id/prescriptions',
          data: form,
        );
        return UploadedPrescription.fromJson(res.data!);
      });

  /// GET /customer/bookings/:id/prescriptions/:documentId
  Future<DocumentUrl> prescriptionUrl(String id, String documentId) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/customer/bookings/$id/prescriptions/$documentId',
        );
        return DocumentUrl.fromJson(res.data!);
      });

  // ---- Visits --------------------------------------------------------------

  /// GET /customer/visits/:id
  Future<CustomerVisitDetail> getVisit(String id) => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/customer/visits/$id');
        return CustomerVisitDetail.fromJson(res.data!);
      });

  /// GET /customer/visits/:id/location — the caregiver's last live fix (or a
  /// fallback estimate) while EN_ROUTE. Returns null when the body is null
  /// (caregiver not EN_ROUTE / no fix available).
  Future<VisitLocationFix?> getVisitLocation(String id) => _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/customer/visits/$id/location',
        );
        final data = res.data;
        return data == null ? null : VisitLocationFix.fromJson(data);
      });

  /// POST /customer/visits/:id/review
  Future<Review> reviewVisit(String id, ReviewInput dto) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/visits/$id/review',
          data: dto.toJson(),
        );
        return Review.fromJson(res.data!);
      });

  /// POST /customer/visits/:id/safety-reports
  Future<SafetyIncidentRow> reportVisitSafety(
    String id, {
    required String description,
    IncidentPriority? priority,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/visits/$id/safety-reports',
          data: {
            'description': description,
            if (priority != null) 'priority': priority.wire,
          },
        );
        return SafetyIncidentRow.fromJson(res.data!);
      });

  /// POST /sos
  Future<SosResult> sos({required String visitId, String? note}) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/sos',
          data: {
            'visitId': visitId,
            'note': ?note,
          },
        );
        return SosResult.fromJson(res.data!);
      });

  /// GET /customer/visits/:id/medical-orders
  Future<List<MedicalOrder>> visitMedicalOrders(String id) => _call(() async {
        final res = await _dio.get<List<dynamic>>(
          '/customer/visits/$id/medical-orders',
        );
        return _list(res.data, MedicalOrder.fromJson);
      });

  /// GET /customer/visits/:id/medical-orders/:orderId/pdf — raw PDF bytes.
  Future<Uint8List> medicalOrderPdf(String id, String orderId) =>
      _call(() async {
        final res = await _dio.get<List<int>>(
          '/customer/visits/$id/medical-orders/$orderId/pdf',
          options: Options(responseType: ResponseType.bytes),
        );
        return Uint8List.fromList(res.data ?? const []);
      });

  // ---- Teleconsultations (Doctor-only) -------------------------------------

  /// GET /teleconsultations/doctors
  Future<List<TeleconsultDoctor>> listTeleconsultDoctors() => _call(() async {
        final res = await _dio
            .get<Map<String, dynamic>>('/teleconsultations/doctors');
        return _list(res.data?['items'], TeleconsultDoctor.fromJson);
      });

  /// GET /teleconsultations
  Future<List<TeleconsultationSummary>> listMyTeleconsultations() =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/teleconsultations',
          queryParameters: {'limit': 30},
        );
        return _list(res.data?['items'], TeleconsultationSummary.fromJson);
      });

  /// POST /teleconsultations
  Future<CreateTeleconsultationResult> createTeleconsultation({
    required String doctorId,
    required String patientId,
    required String mode,
    String? scheduledStartAt,
    required String chiefComplaint,
    required bool consentAccepted,
    required String paymentMethod,
    String? promoCode,
    String? mobileNumber,
    String? cnicLast6,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/teleconsultations',
          data: {
            'doctorId': doctorId,
            'patientId': patientId,
            'mode': mode,
            'scheduledStartAt': ?scheduledStartAt,
            'chiefComplaint': chiefComplaint,
            'consentAccepted': consentAccepted,
            'paymentMethod': paymentMethod,
            if (promoCode != null && promoCode.isNotEmpty)
              'promoCode': promoCode,
            if (mobileNumber != null && mobileNumber.isNotEmpty)
              'mobileNumber': mobileNumber,
            if (cnicLast6 != null && cnicLast6.isNotEmpty)
              'cnicLast6': cnicLast6,
          },
        );
        return CreateTeleconsultationResult.fromJson(res.data!);
      });

  // ---- Payments ------------------------------------------------------------

  /// POST /customer/payments. CASH returns the bare payment; JAZZCASH with
  /// mobile+CNIC settles directly via MWALLET; CARD returns a checkout form/URL.
  Future<InitiatePaymentResult> initiatePayment({
    required String visitId,
    required PaymentMethod method,
    String? mobileNumber,
    String? cnicLast6,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/payments',
          data: {
            'visitId': visitId,
            'method': method.wire,
            if (mobileNumber != null && mobileNumber.isNotEmpty)
              'mobileNumber': mobileNumber,
            if (cnicLast6 != null && cnicLast6.isNotEmpty)
              'cnicLast6': cnicLast6,
          },
        );
        return InitiatePaymentResult.fromJson(res.data!);
      });

  /// POST /customer/payments/:id/confirm-cash
  Future<CustomerPayment> confirmCash(String id, {String? note}) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/payments/$id/confirm-cash',
          data: note != null ? {'note': note} : <String, dynamic>{},
        );
        return CustomerPayment.fromJson(res.data!);
      });

  /// POST /customer/payments/:id/confirm-stripe
  Future<CustomerPaymentWithVisit> confirmStripe(String id) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/customer/payments/$id/confirm-stripe',
        );
        return CustomerPaymentWithVisit.fromJson(res.data!);
      });

  /// GET /customer/payments/:id/receipt — raw PDF bytes (PAID only).
  Future<Uint8List> paymentReceipt(String id) => _call(() async {
        final res = await _dio.get<List<int>>(
          '/customer/payments/$id/receipt',
          options: Options(responseType: ResponseType.bytes),
        );
        return Uint8List.fromList(res.data ?? const []);
      });

  /// GET /customer/payments?status=&page=&limit=
  Future<Paginated<CustomerPaymentWithVisit>> listPayments({
    int? page,
    int? limit,
    PaymentStatus? status,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/customer/payments',
          queryParameters: _query({
            'page': page,
            'limit': limit,
            'status': status?.wire,
          }),
        );
        return Paginated.fromJson(
            res.data!, CustomerPaymentWithVisit.fromJson);
      });

  /// GET /customer/payments/:id
  Future<CustomerPaymentWithVisit> getPayment(String id) => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/customer/payments/$id');
        return CustomerPaymentWithVisit.fromJson(res.data!);
      });

  /// PATCH /customer/payments/:id/cancel
  Future<CustomerPayment> cancelPayment(String id) => _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/customer/payments/$id/cancel',
          data: <String, dynamic>{},
        );
        return CustomerPayment.fromJson(res.data!);
      });

  // ---- Disputes ------------------------------------------------------------

  /// GET /disputes
  Future<List<DisputeRow>> listDisputes() => _call(() async {
        final res = await _dio.get<List<dynamic>>('/disputes');
        return _list(res.data, DisputeRow.fromJson);
      });

  /// POST /disputes
  Future<DisputeRow> raiseDispute({
    required String visitId,
    required String description,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/disputes',
          data: {'visitId': visitId, 'description': description},
        );
        return DisputeRow.fromJson(res.data!);
      });

  // ---- Notifications -------------------------------------------------------

  /// GET /notifications?channel=&unread=&page=&limit=
  Future<Paginated<AppNotification>> listNotifications({
    int? page,
    int? limit,
    String? channel,
    bool? unread,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/notifications',
          queryParameters: _query({
            'page': page,
            'limit': limit,
            'channel': channel,
            'unread': unread,
          }),
        );
        return Paginated.fromJson(res.data!, AppNotification.fromJson);
      });

  /// POST /notifications/read — returns the number of rows updated.
  Future<int> markNotificationsRead({List<String>? ids, String? before}) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/notifications/read',
          data: {
            'ids': ?ids,
            'before': ?before,
          },
        );
        return (res.data?['updated'] as num?)?.toInt() ?? 0;
      });

  // ---- Notification preferences -------------------------------------------

  /// GET /notifications/preferences — per-channel opt-in/opt-out for the caller
  /// (PUSH / SMS / WHATSAPP / EMAIL). Role-shared: the same path for both roles.
  @override
  Future<List<NotificationPref>> getNotificationPreferences() =>
      _call(() async {
        final res = await _dio
            .get<List<dynamic>>('/notifications/preferences');
        return NotificationPref.parseList(res.data ?? const []);
      });

  /// PATCH /notifications/preferences — opts one channel in/out; the backend
  /// returns the full updated list (safety-critical alerts ignore this).
  @override
  Future<List<NotificationPref>> updateNotificationPreferences({
    required NotificationChannelPref channel,
    required bool enabled,
  }) =>
      _call(() async {
        final res = await _dio.patch<List<dynamic>>(
          '/notifications/preferences',
          data: {'channel': channel.wire, 'enabled': enabled},
        );
        return NotificationPref.parseList(res.data ?? const []);
      });

  // ---- Helpers -------------------------------------------------------------

  List<T> _list<T>(
    List<dynamic>? data,
    T Function(Map<String, dynamic>) item,
  ) =>
      (data ?? const [])
          .map((e) => item(e as Map<String, dynamic>))
          .toList(growable: false);

  /// Drops null / empty-string query values, mirroring the RN `buildUrl`.
  Map<String, dynamic> _query(Map<String, dynamic> raw) {
    final out = <String, dynamic>{};
    raw.forEach((k, v) {
      if (v != null && v != '') out[k] = v;
    });
    return out;
  }

  Future<T> _call<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on DioException catch (e) {
      final err = e.error;
      if (err is ApiError) throw err;
      throw ApiError(e.response?.statusCode ?? 0, _message(e));
    }
  }

  String _message(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      final m = data['message'];
      return m is List ? m.join(', ') : m.toString();
    }
    return e.message ?? kNetworkErrorMessage;
  }
}
