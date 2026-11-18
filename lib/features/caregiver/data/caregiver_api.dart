import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_error.dart';
import '../../settings/domain/notification_prefs.dart';
import '../domain/api_results.dart';
import '../domain/availability.dart';
import '../domain/booking.dart';
import '../domain/caregiver_profile.dart';
import '../domain/earnings.dart';
import '../domain/enums.dart';
import '../domain/medical_order.dart';
import '../domain/notification.dart';
import '../domain/paginated.dart';
import '../domain/payment.dart';
import '../domain/safety.dart';
import '../domain/visit.dart';

/// Thin client over the caregiver endpoints. Mirrors the RN
/// `carenative/src/api/caregiver/api.ts` surface one method per route, and
/// unwraps [DioException] into [ApiError] (same pattern as `AuthApi`).
///
/// Must be constructed with the [Dio] bound to the caregiver session.
class CaregiverApi implements NotificationPrefsApi {
  CaregiverApi(this._dio);
  final Dio _dio;

  // ---- Profile ------------------------------------------------------------

  /// POST /caregiver/register
  Future<CaregiverProfileRow> register(RegisterCaregiverInput dto) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/register',
          data: dto.toJson(),
        );
        return CaregiverProfileRow.fromJson(res.data!);
      });

  /// GET /caregiver/profile
  Future<MyCaregiverProfile> getProfile() => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/caregiver/profile');
        return MyCaregiverProfile.fromJson(res.data!);
      });

  /// PATCH /caregiver/profile
  Future<CaregiverProfileRow> updateProfile(
          UpdateCaregiverProfileInput dto) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/caregiver/profile',
          data: dto.toJson(),
        );
        return CaregiverProfileRow.fromJson(res.data!);
      });

  /// POST /caregiver/documents (multipart: file + type)
  Future<CaregiverDocument> uploadDocument(
          MultipartFile file, DocType type) =>
      _call(() async {
        final form = FormData.fromMap({
          'file': file,
          'type': type.wire,
        });
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/documents',
          data: form,
        );
        return CaregiverDocument.fromJson(res.data!);
      });

  /// GET /caregiver/documents/:id/url
  Future<SignedUrl> documentUrl(String id) => _call(() async {
        final res = await _dio
            .get<Map<String, dynamic>>('/caregiver/documents/$id/url');
        return SignedUrl.fromJson(res.data!);
      });

  /// DELETE /caregiver/documents/:id — remove a wrongly-uploaded document so it
  /// can be re-uploaded. The backend only allows this before the profile is
  /// APPROVED (returns 400 afterwards).
  Future<void> deleteDocument(String id) =>
      _call(() => _dio.delete('/caregiver/documents/$id'));

  /// POST /caregiver/photo (multipart: file)
  Future<PhotoUploadResult> uploadPhoto(MultipartFile file) =>
      _call(() async {
        final form = FormData.fromMap({'file': file});
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/photo',
          data: form,
        );
        return PhotoUploadResult.fromJson(res.data!);
      });

  /// DELETE /customer/me/photo — the shared identity endpoint clears the photo
  /// on both the User and CaregiverProfile rows for every role, including caregivers.
  Future<void> removeMePhoto() =>
      _call(() => _dio.delete('/customer/me/photo'));

  /// GET /caregiver/photo/url — 404 when photoKey is null.
  Future<SignedUrl> photoUrl() => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/caregiver/photo/url');
        return SignedUrl.fromJson(res.data!);
      });

  /// GET /caregiver/service-areas
  Future<List<CaregiverServiceArea>> serviceAreas() => _call(() async {
        final res =
            await _dio.get<List<dynamic>>('/caregiver/service-areas');
        return (res.data ?? const [])
            .map((e) =>
                CaregiverServiceArea.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  /// PATCH /customer/me — the only route that sets the display name and the
  /// preferred app language; it works for any role (there is no `/caregiver/me`).
  /// The response is a partial `Me` (no `role`), so this just fires the update;
  /// callers reload `/me` afterwards to refresh the auth state.
  Future<void> updateMe({
    String? fullName,
    String? email,
    String? preferredLanguage,
  }) =>
      _call(() => _dio.patch<Map<String, dynamic>>(
            '/customer/me',
            data: {
              'fullName': ?fullName,
              'email': ?email,
              'preferredLanguage': ?preferredLanguage,
            },
          ));

  /// PUT /caregiver/service-areas — full replace.
  Future<List<CaregiverServiceArea>> setServiceAreas(
          List<ServiceAreaInput> areas) =>
      _call(() async {
        final res = await _dio.put<List<dynamic>>(
          '/caregiver/service-areas',
          data: {'areas': areas.map((a) => a.toJson()).toList()},
        );
        return (res.data ?? const [])
            .map((e) =>
                CaregiverServiceArea.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  // ---- Availability -------------------------------------------------------

  /// GET /caregiver/availability
  Future<Availability> getAvailability() => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/caregiver/availability');
        return Availability.fromJson(res.data!);
      });

  /// PUT /caregiver/availability — full replace.
  Future<Availability> putAvailability(List<AvailabilityRuleInput> rules) =>
      _call(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          '/caregiver/availability',
          data: {'rules': rules.map((r) => r.toJson()).toList()},
        );
        return Availability.fromJson(res.data!);
      });

  /// POST /caregiver/availability/blocks
  Future<AvailabilityBlock> addAvailabilityBlock({
    required String startDate,
    required String endDate,
    String? reason,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/availability/blocks',
          data: {
            'startDate': startDate,
            'endDate': endDate,
            'reason': ?reason,
          },
        );
        return AvailabilityBlock.fromJson(res.data!);
      });

  /// DELETE /caregiver/availability/blocks/:id
  Future<void> deleteAvailabilityBlock(String id) =>
      _call(() => _dio.delete('/caregiver/availability/blocks/$id'));

  /// PUT /caregiver/available-now — opt in/out of immediate requests.
  Future<AvailableNowStatus> setAvailableNow(bool available) =>
      _call(() async {
        final res = await _dio.put<Map<String, dynamic>>(
          '/caregiver/available-now',
          data: {'available': available},
        );
        return AvailableNowStatus.fromJson(res.data!);
      });

  /// Profile location is intentionally never written from the app. Service areas
  /// are saved only through [setServiceAreas]; a visit's live GPS goes to the
  /// visit-specific Redis/ETA channel below and is not stored in Postgres.

  // ---- Bookings -----------------------------------------------------------

  /// GET /caregiver/bookings?status=
  Future<Paginated<CaregiverBookingListItem>> listBookings({
    int? page,
    int? limit,
    CaregiverBookingStatus? status,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/caregiver/bookings',
          queryParameters: {
            'page': ?page,
            'limit': ?limit,
            if (status != null) 'status': status.wire,
          },
        );
        return Paginated.fromJson(
            res.data!, CaregiverBookingListItem.fromJson);
      });

  /// POST /caregiver/bookings/:id/accept
  Future<BookingDetail> acceptBooking(String id) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
            '/caregiver/bookings/$id/accept');
        return BookingDetail.fromJson(res.data!);
      });

  /// POST /caregiver/bookings/:id/decline
  Future<BookingDetail> declineBooking(String id, {String? reason}) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/bookings/$id/decline',
          data: reason != null ? {'reason': reason} : <String, dynamic>{},
        );
        return BookingDetail.fromJson(res.data!);
      });

  /// GET /caregiver/bookings/:id/prescriptions/:documentId
  Future<PrescriptionUrl> prescriptionUrl(
          String bookingId, String documentId) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
            '/caregiver/bookings/$bookingId/prescriptions/$documentId');
        return PrescriptionUrl.fromJson(res.data!);
      });

  // ---- Visits -------------------------------------------------------------

  /// GET /caregiver/visits?status=&date=&from=&to=&sort=
  Future<Paginated<CaregiverVisitListItem>> listVisits({
    int? page,
    int? limit,
    VisitStatus? status,
    String? date,
    String? from,
    String? to,
    String? sort, // 'asc' | 'desc'
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/caregiver/visits',
          queryParameters: {
            'page': ?page,
            'limit': ?limit,
            if (status != null) 'status': status.wire,
            'date': ?date,
            'from': ?from,
            'to': ?to,
            'sort': ?sort,
          },
        );
        return Paginated.fromJson(res.data!, CaregiverVisitListItem.fromJson);
      });

  /// GET /caregiver/visits/:id
  Future<CaregiverVisitDetail> getVisit(String id) => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/caregiver/visits/$id');
        return CaregiverVisitDetail.fromJson(res.data!);
      });

  /// POST /caregiver/visits/:id/en-route
  Future<Visit> enRoute(String id) => _call(() async {
        final res = await _dio
            .post<Map<String, dynamic>>('/caregiver/visits/$id/en-route');
        return Visit.fromJson(res.data!);
      });

  /// POST /caregiver/visits/:id/location — share a live GPS fix while EN_ROUTE.
  /// The server caches it, derives an ETA, and pushes `visit.location` to the
  /// customer. Rejected unless the visit is EN_ROUTE.
  Future<void> postVisitLocation(String id, double lat, double lng) => _call(
      () => _dio.post('/caregiver/visits/$id/location',
          data: {'lat': lat, 'lng': lng}));

  /// POST /caregiver/visits/:id/check-in-otp — code is SMSed to the customer.
  Future<CheckInOtpResult> checkInOtp(String id) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
            '/caregiver/visits/$id/check-in-otp');
        return CheckInOtpResult.fromJson(res.data!);
      });

  /// POST /caregiver/visits/:id/check-in
  Future<Visit> checkIn(String id, CheckInInput dto) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/visits/$id/check-in',
          data: dto.toJson(),
        );
        return Visit.fromJson(res.data!);
      });

  /// POST /caregiver/visits/:id/check-out
  Future<Visit> checkOut(String id, CheckInInput dto) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/visits/$id/check-out',
          data: dto.toJson(),
        );
        return Visit.fromJson(res.data!);
      });

  /// POST /caregiver/visits/:id/note — completes the visit.
  Future<CaregiverVisitDetail> addVisitNote(String id, String summary) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/visits/$id/note',
          data: {'summary': summary},
        );
        return CaregiverVisitDetail.fromJson(res.data!);
      });

  // ---- Medical orders -----------------------------------------------------

  /// GET /caregiver/visits/:visitId/medical-orders — newest first.
  Future<List<MedicalOrder>> listMedicalOrders(String visitId) =>
      _call(() async {
        final res = await _dio.get<List<dynamic>>(
            '/caregiver/visits/$visitId/medical-orders');
        return (res.data ?? const [])
            .map((e) => MedicalOrder.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  /// POST /caregiver/visits/:visitId/medical-orders — doctor-only.
  Future<MedicalOrder> createMedicalOrder(
          String visitId, CreateMedicalOrderInput dto) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/visits/$visitId/medical-orders',
          data: dto.toJson(),
        );
        return MedicalOrder.fromJson(res.data!);
      });

  /// GET /caregiver/visits/:visitId/medical-orders/:id/pdf — branded PDF bytes.
  Future<Uint8List> medicalOrderPdf(String visitId, String id) =>
      _call(() => _bytes(
          '/caregiver/visits/$visitId/medical-orders/$id/pdf'));

  // ---- Payments -----------------------------------------------------------

  /// POST /caregiver/payments/:id/confirm-cash — CASH + PENDING only.
  Future<CaregiverPaymentRow> confirmCash(String paymentId) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
            '/caregiver/payments/$paymentId/confirm-cash');
        return CaregiverPaymentRow.fromJson(res.data!);
      });

  /// GET /caregiver/payments/:id/receipt — the payment record PDF bytes.
  Future<Uint8List> paymentReceipt(String paymentId) =>
      _call(() => _bytes('/caregiver/payments/$paymentId/receipt'));

  // ---- Money --------------------------------------------------------------

  /// GET /caregiver/earnings
  Future<Earnings> earnings() => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/caregiver/earnings');
        return Earnings.fromJson(res.data!);
      });

  /// GET /caregiver/payouts?status=
  Future<Paginated<CaregiverPayoutRequest>> payouts({
    int? page,
    int? limit,
    PayoutStatus? status,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/caregiver/payouts',
          queryParameters: {
            'page': ?page,
            'limit': ?limit,
            if (status != null) 'status': status.wire,
          },
        );
        return Paginated.fromJson(res.data!, CaregiverPayoutRequest.fromJson);
      });

  /// GET /caregiver/payouts/:id/receipt — the transfer receipt PDF bytes.
  Future<Uint8List> payoutReceipt(String id) =>
      _call(() => _bytes('/caregiver/payouts/$id/receipt'));

  /// POST /caregiver/payouts/:id/confirm-received — TRANSFERRED → PAID.
  Future<PayoutRequestRow> confirmPayoutReceived(String id) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
            '/caregiver/payouts/$id/confirm-received');
        return PayoutRequestRow.fromJson(res.data!);
      });

  /// POST /caregiver/payouts/:id/report-not-received
  Future<PayoutRequestRow> reportPayoutNotReceived(String id, String note) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/payouts/$id/report-not-received',
          data: {'note': note},
        );
        return PayoutRequestRow.fromJson(res.data!);
      });

  /// POST /caregiver/payouts
  Future<PayoutRequestRow> requestPayout({
    required String payoutAccountId,
    required int amount,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/payouts',
          data: {'payoutAccountId': payoutAccountId, 'amount': amount},
        );
        return PayoutRequestRow.fromJson(res.data!);
      });

  /// GET /caregiver/payout-accounts
  Future<List<PayoutAccount>> payoutAccounts() => _call(() async {
        final res =
            await _dio.get<List<dynamic>>('/caregiver/payout-accounts');
        return (res.data ?? const [])
            .map((e) => PayoutAccount.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  /// POST /caregiver/payout-accounts
  Future<PayoutAccount> createPayoutAccount(PayoutAccountInput dto) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/payout-accounts',
          data: dto.toJson(),
        );
        return PayoutAccount.fromJson(res.data!);
      });

  /// PATCH /caregiver/payout-accounts/:id
  Future<PayoutAccount> updatePayoutAccount(
          String id, UpdatePayoutAccountInput dto) =>
      _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/caregiver/payout-accounts/$id',
          data: dto.toJson(),
        );
        return PayoutAccount.fromJson(res.data!);
      });

  /// DELETE /caregiver/payout-accounts/:id
  Future<void> deletePayoutAccount(String id) =>
      _call(() => _dio.delete('/caregiver/payout-accounts/$id'));

  // ---- Safety & disputes --------------------------------------------------

  /// GET /caregiver/safety-reports
  Future<List<SafetyIncidentRow>> safetyReports() => _call(() async {
        final res =
            await _dio.get<List<dynamic>>('/caregiver/safety-reports');
        return (res.data ?? const [])
            .map((e) => SafetyIncidentRow.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  /// POST /caregiver/safety-reports
  Future<SafetyIncidentRow> reportSafety({
    required String visitId,
    required String description,
    IncidentPriority? priority,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/caregiver/safety-reports',
          data: {
            'visitId': visitId,
            'description': description,
            if (priority != null) 'priority': priority.wire,
          },
        );
        return SafetyIncidentRow.fromJson(res.data!);
      });

  /// POST /sos
  Future<SosResult> sos(SosInput dto) => _call(() async {
        final res =
            await _dio.post<Map<String, dynamic>>('/sos', data: dto.toJson());
        return SosResult.fromJson(res.data!);
      });

  /// GET /disputes
  Future<List<DisputeRow>> disputes() => _call(() async {
        final res = await _dio.get<List<dynamic>>('/disputes');
        return (res.data ?? const [])
            .map((e) => DisputeRow.fromJson(e as Map<String, dynamic>))
            .toList();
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

  // ---- Notifications ------------------------------------------------------

  /// GET /notifications?channel=&unread=
  Future<Paginated<AppNotification>> notifications({
    int? page,
    int? limit,
    String? channel,
    bool? unread,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/notifications',
          queryParameters: {
            'page': ?page,
            'limit': ?limit,
            'channel': ?channel,
            'unread': ?unread,
          },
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
        return res.data!['updated'] as int;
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

  // ---- Internals ----------------------------------------------------------

  Future<Uint8List> _bytes(String path) async {
    final res = await _dio.get<List<int>>(
      path,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(res.data ?? const []);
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
