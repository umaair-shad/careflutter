import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/network/api_error.dart';
import 'package:caresaath/features/caregiver/data/caregiver_api.dart';
import 'package:caresaath/features/caregiver/domain/availability.dart';
import 'package:caresaath/features/caregiver/domain/caregiver_profile.dart';
import 'package:caresaath/features/caregiver/domain/enums.dart';
import 'package:caresaath/features/caregiver/domain/medical_order.dart';
import 'package:caresaath/features/caregiver/domain/visit.dart';

class RecordingAdapter implements HttpClientAdapter {
  RecordingAdapter(this.handler);
  final (int, Object?) Function(RequestOptions o) handler;
  final List<({String method, String path, Object? body, Map<String, dynamic> query})>
      calls = [];

  @override
  Future<ResponseBody> fetch(
      RequestOptions options, Stream<Uint8List>? rs, Future<void>? c) async {
    calls.add((
      method: options.method,
      path: options.path,
      body: options.data,
      query: options.queryParameters,
    ));
    final (status, body) = handler(options);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json']
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

CaregiverApi apiWith(RecordingAdapter a) {
  final dio = Dio(BaseOptions(baseUrl: 'https://x/api/v1'));
  dio.httpClientAdapter = a;
  return CaregiverApi(dio);
}

void main() {
  test('register POSTs /caregiver/register with serialised body', () async {
    final a = RecordingAdapter((o) => (201, _profileJson));
    final api = apiWith(a);

    final p = await api.register(const RegisterCaregiverInput(
      cnic: '35201-1234567-1',
      licenseNumber: 'PMDC-123',
      licenseBody: LicenseBody.pmdc,
      specialty: Specialty.doctor,
      serviceCities: ['Lahore'],
      ratePerVisit: 250000,
      pmdcExpiryDate: '2027-01-01',
    ));

    expect(p.id, 'cg1');
    expect(a.calls.single.method, 'POST');
    expect(a.calls.single.path, '/caregiver/register');
    final body = a.calls.single.body as Map;
    expect(body['licenseBody'], 'PMDC');
    expect(body['specialty'], 'DOCTOR');
    expect(body['serviceCities'], ['Lahore']);
    expect(body['pmdcExpiryDate'], '2027-01-01');
  });

  test('getProfile GETs /caregiver/profile', () async {
    final a = RecordingAdapter((o) => (200, {
          ..._profileJson,
          'documents': [],
          'credentialReviews': [],
          'commissionRate': _commissionJson,
          'acceptingImmediate': true,
          'availableNow': false,
        }));
    final api = apiWith(a);

    final mp = await api.getProfile();
    expect(mp.profile.id, 'cg1');
    expect(mp.acceptingImmediate, true);
    expect(a.calls.single.method, 'GET');
    expect(a.calls.single.path, '/caregiver/profile');
  });

  test('updateProfile PATCHes /caregiver/profile with only set fields',
      () async {
    final a = RecordingAdapter((o) => (200, _profileJson));
    final api = apiWith(a);

    await api.updateProfile(const UpdateCaregiverProfileInput(
      ratePerVisit: 300000,
      bio: 'Updated',
    ));
    expect(a.calls.single.method, 'PATCH');
    expect(a.calls.single.path, '/caregiver/profile');
    final body = a.calls.single.body as Map;
    expect(body, {'ratePerVisit': 300000, 'bio': 'Updated'});
  });

  test('putAvailability PUTs /caregiver/availability wrapping rules', () async {
    final a = RecordingAdapter((o) => (200, {'rules': [], 'blocks': []}));
    final api = apiWith(a);

    await api.putAvailability(const [
      AvailabilityRuleInput(dayOfWeek: 1, startTime: '09:00', endTime: '17:00'),
    ]);
    expect(a.calls.single.method, 'PUT');
    expect(a.calls.single.path, '/caregiver/availability');
    final body = a.calls.single.body as Map;
    expect((body['rules'] as List).single, {
      'dayOfWeek': 1,
      'startTime': '09:00',
      'endTime': '17:00',
    });
  });

  test('setAvailableNow PUTs /caregiver/available-now', () async {
    final a = RecordingAdapter((o) => (200, {
          'acceptingImmediate': true,
          'availableNow': true,
          'locationUpdatedAt': '2026-02-01T00:00:00.000Z',
        }));
    final api = apiWith(a);

    final s = await api.setAvailableNow(true);
    expect(s.availableNow, true);
    expect(a.calls.single.method, 'PUT');
    expect(a.calls.single.path, '/caregiver/available-now');
    expect((a.calls.single.body as Map)['available'], true);
  });

  test('listBookings GETs with status query param', () async {
    final a = RecordingAdapter((o) =>
        (200, {'items': [], 'page': 1, 'limit': 20, 'total': 0}));
    final api = apiWith(a);

    await api.listBookings(
        page: 1, limit: 20, status: CaregiverBookingStatus.requested);
    expect(a.calls.single.method, 'GET');
    expect(a.calls.single.path, '/caregiver/bookings');
    expect(a.calls.single.query['status'], 'REQUESTED');
    expect(a.calls.single.query['page'], 1);
  });

  test('declineBooking POSTs reason when given', () async {
    final a = RecordingAdapter((o) => (200, _bookingDetailJson));
    final api = apiWith(a);

    await api.declineBooking('bk1', reason: 'Unavailable');
    expect(a.calls.single.method, 'POST');
    expect(a.calls.single.path, '/caregiver/bookings/bk1/decline');
    expect((a.calls.single.body as Map)['reason'], 'Unavailable');
  });

  test('checkIn POSTs /caregiver/visits/:id/check-in with method+coords',
      () async {
    final a = RecordingAdapter((o) => (200, _visitJson));
    final api = apiWith(a);

    final v = await api.checkIn(
        'v1', const CheckInInput(method: CheckMethod.gps, lat: 31.5, lng: 74.3));
    expect(v.status, VisitStatus.checkedIn);
    expect(a.calls.single.path, '/caregiver/visits/v1/check-in');
    final body = a.calls.single.body as Map;
    expect(body['method'], 'GPS');
    expect(body['lat'], 31.5);
  });

  test('createMedicalOrder POSTs serialised medicines', () async {
    final a = RecordingAdapter((o) => (201, {
          'id': 'mo1',
          'visitId': 'v1',
          'doctorId': 'cg1',
          'patientId': 'pt1',
          'diagnosis': 'Flu',
          'medicines': [],
          'labTests': [],
          'createdAt': '2026-02-01T00:00:00.000Z',
        }));
    final api = apiWith(a);

    await api.createMedicalOrder(
      'v1',
      const CreateMedicalOrderInput(
        diagnosis: 'Flu',
        medicines: [Medicine(name: 'Panadol', dosage: '500mg')],
      ),
    );
    expect(a.calls.single.path, '/caregiver/visits/v1/medical-orders');
    final body = a.calls.single.body as Map;
    expect(body['diagnosis'], 'Flu');
    expect((body['medicines'] as List).single,
        {'name': 'Panadol', 'dosage': '500mg'});
  });

  test('requestPayout POSTs /caregiver/payouts', () async {
    final a = RecordingAdapter((o) => (201, {
          'id': 'pr1',
          'caregiverId': 'cg1',
          'payoutAccountId': 'pa1',
          'amount': 300000,
          'status': 'REQUESTED',
          'requestedAt': '2026-02-01T00:00:00.000Z',
          'processedAt': null,
        }));
    final api = apiWith(a);

    final r = await api.requestPayout(payoutAccountId: 'pa1', amount: 300000);
    expect(r.amount, 300000);
    expect(a.calls.single.path, '/caregiver/payouts');
    final body = a.calls.single.body as Map;
    expect(body['payoutAccountId'], 'pa1');
    expect(body['amount'], 300000);
  });

  test('markNotificationsRead POSTs ids and returns updated count', () async {
    final a = RecordingAdapter((o) => (200, {'updated': 3}));
    final api = apiWith(a);

    final n = await api.markNotificationsRead(ids: ['n1', 'n2', 'n3']);
    expect(n, 3);
    expect(a.calls.single.path, '/notifications/read');
    expect((a.calls.single.body as Map)['ids'], ['n1', 'n2', 'n3']);
  });

  test('deleteAvailabilityBlock DELETEs the block path', () async {
    final a = RecordingAdapter((o) => (200, {'ok': true}));
    final api = apiWith(a);

    await api.deleteAvailabilityBlock('b1');
    expect(a.calls.single.method, 'DELETE');
    expect(a.calls.single.path, '/caregiver/availability/blocks/b1');
  });

  test('error responses surface as ApiError with server message', () async {
    final a = RecordingAdapter((o) => (409, {'message': 'Already checked in'}));
    final api = apiWith(a);

    expect(
      () => api.checkIn('v1', const CheckInInput(method: CheckMethod.gps)),
      throwsA(isA<ApiError>()
          .having((e) => e.status, 'status', 409)
          .having((e) => e.message, 'message', 'Already checked in')),
    );
  });
}

const _commissionJson = {
  'id': 'cr1',
  'category': 'DOCTOR',
  'percentage': '15.00',
  'effectiveFrom': '2025-01-01T00:00:00.000Z',
  'createdAt': '2025-01-01T00:00:00.000Z',
  'updatedAt': '2025-01-01T00:00:00.000Z',
};

const _profileJson = {
  'id': 'cg1',
  'userId': 'u1',
  'cnic': '***********11-1',
  'licenseNumber': 'PMDC-123',
  'licenseBody': 'PMDC',
  'specialty': 'DOCTOR',
  'experienceYears': 8,
  'bio': 'Experienced',
  'photoKey': null,
  'serviceArea': {
    'cities': ['Lahore']
  },
  'ratePerVisit': 250000,
  'commissionRateId': 'cr1',
  'verificationStatus': 'APPROVED',
  'approvedAt': '2026-01-01T00:00:00.000Z',
  'reverifyDueAt': null,
  'ratingAverage': '4.80',
  'ratingCount': 12,
  'createdAt': '2025-12-01T00:00:00.000Z',
  'updatedAt': '2026-01-01T00:00:00.000Z',
};

const _visitJson = {
  'id': 'v1',
  'bookingId': 'bk1',
  'scheduledDate': '2026-02-01T00:00:00.000Z',
  'timeWindowStart': '09:00',
  'timeWindowEnd': '11:00',
  'status': 'CHECKED_IN',
  'enRouteAt': null,
  'checkInAt': '2026-02-01T09:05:00.000Z',
  'checkOutAt': null,
  'checkInMethod': 'GPS',
  'checkOutMethod': null,
  'checkInLat': '31.5',
  'checkInLng': '74.3',
  'checkOutLat': null,
  'checkOutLng': null,
  'rescheduledFromId': null,
  'createdAt': '2026-01-30T00:00:00.000Z',
  'updatedAt': '2026-02-01T09:05:00.000Z',
};

const _bookingDetailJson = {
  'id': 'bk1',
  'customerId': 'cu1',
  'patientId': 'pt1',
  'caregiverId': 'cg1',
  'addressId': 'ad1',
  'type': 'SINGLE',
  'recurrenceRule': null,
  'startDate': '2026-02-01T00:00:00.000Z',
  'endDate': '2026-02-01T00:00:00.000Z',
  'timeWindowStart': '09:00',
  'timeWindowEnd': '11:00',
  'serviceType': 'NURSING',
  'rateSnapshot': 120000,
  'promoCodeId': null,
  'discountAmount': 0,
  'status': 'DECLINED',
  'respondBy': '2026-01-31T00:00:00.000Z',
  'cancelledAt': null,
  'cancelledById': null,
  'cancelReason': null,
  'createdAt': '2026-01-30T00:00:00.000Z',
  'updatedAt': '2026-01-30T00:00:00.000Z',
  'visits': [],
  'patient': {'id': 'pt1', 'name': 'Dada', 'relationship': 'FAMILY_MEMBER'},
  'address': {
    'id': 'ad1',
    'userId': 'cu1',
    'label': 'Home',
    'addressLine': '1 St',
    'city': 'Lahore',
    'latitude': '31.5',
    'longitude': '74.3',
    'createdAt': '2026-01-01T00:00:00.000Z',
    'updatedAt': '2026-01-01T00:00:00.000Z',
  },
  'caregiver': {'id': 'cg1', 'specialty': 'NURSING', 'userId': 'u1'},
  'prescriptions': [],
};
