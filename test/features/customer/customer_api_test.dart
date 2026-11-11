import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/network/api_error.dart';
import 'package:caresaath/features/customer/data/customer_api.dart';
import 'package:caresaath/features/customer/domain/address.dart';
import 'package:caresaath/features/customer/domain/booking.dart';
import 'package:caresaath/features/customer/domain/customer_enums.dart';
import 'package:caresaath/features/customer/domain/patient.dart';
import 'package:caresaath/features/customer/domain/profile.dart';
import 'package:caresaath/features/customer/domain/review.dart';

/// Records every outgoing request and returns a caller-supplied (status, body).
class RecordingAdapter implements HttpClientAdapter {
  RecordingAdapter(this.handler);
  final (int, Object?) Function(RequestOptions o) handler;
  final List<({String method, String path, Map<String, dynamic> query, Object? body})>
      calls = [];

  @override
  Future<ResponseBody> fetch(
      RequestOptions options, Stream<Uint8List>? rs, Future<void>? c) async {
    calls.add((
      method: options.method,
      path: options.path,
      query: options.queryParameters,
      body: options.data,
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

CustomerApi apiWith(RecordingAdapter a) {
  final dio = Dio(BaseOptions(baseUrl: 'https://x/api/v1'));
  dio.httpClientAdapter = a;
  return CustomerApi(dio);
}

void main() {
  test('getMe GETs /customer/me', () async {
    final a = RecordingAdapter((o) => (
          200,
          {'id': 'u1', 'phone': '+92', 'role': 'CUSTOMER', 'fullName': 'Sara'}
        ));
    final me = await apiWith(a).getMe();
    expect(me.role, 'CUSTOMER');
    expect(a.calls.single.method, 'GET');
    expect(a.calls.single.path, '/customer/me');
  });

  test('updateMe PATCHes /customer/me with only the set fields', () async {
    final a = RecordingAdapter((o) => (
          200,
          {'id': 'u1', 'phone': '+92', 'fullName': 'Sara', 'preferredLanguage': 'UR'}
        ));
    final res = await apiWith(a)
        .updateMe(const UpdateProfileInput(preferredLanguage: 'UR'));
    expect(res.preferredLanguage, 'UR');
    expect(a.calls.single.method, 'PATCH');
    expect(a.calls.single.path, '/customer/me');
    final body = a.calls.single.body as Map;
    expect(body['preferredLanguage'], 'UR');
    expect(body.containsKey('fullName'), isFalse);
  });

  test('createPatient POSTs /customer/patients with the DTO body', () async {
    final a = RecordingAdapter((o) => (
          201,
          {
            'id': 'p1',
            'ownerUserId': 'u1',
            'name': 'Dadi',
            'relationship': 'FAMILY_MEMBER',
            'createdAt': 't',
            'updatedAt': 't',
          }
        ));
    final p = await apiWith(a).createPatient(const PatientInput(
      name: 'Dadi',
      relationship: PatientRelation.familyMember,
    ));
    expect(p.name, 'Dadi');
    expect(a.calls.single.method, 'POST');
    expect(a.calls.single.path, '/customer/patients');
    expect((a.calls.single.body as Map)['relationship'], 'FAMILY_MEMBER');
  });

  test('listPatients GETs a bare array and maps it', () async {
    final a = RecordingAdapter((o) => (
          200,
          [
            {
              'id': 'p1',
              'ownerUserId': 'u1',
              'name': 'Dadi',
              'relationship': 'SELF',
              'createdAt': 't',
              'updatedAt': 't',
            }
          ]
        ));
    final list = await apiWith(a).listPatients();
    expect(list.single.name, 'Dadi');
    expect(a.calls.single.path, '/customer/patients');
  });

  test('removeAddress DELETEs /customer/addresses/:id', () async {
    final a = RecordingAdapter((o) => (200, {'ok': true}));
    await apiWith(a).removeAddress('ad9');
    expect(a.calls.single.method, 'DELETE');
    expect(a.calls.single.path, '/customer/addresses/ad9');
  });

  test('updateAddress PATCHes the full address DTO', () async {
    final a = RecordingAdapter((o) => (
          200,
          {
            'id': 'ad1',
            'userId': 'u1',
            'addressLine': '9 New Rd',
            'city': 'Lahore',
            'latitude': '31.5',
            'longitude': '74.3',
            'createdAt': 't',
            'updatedAt': 't',
          }
        ));
    await apiWith(a).updateAddress(
        'ad1',
        const AddressInput(
          addressLine: '9 New Rd',
          city: 'Lahore',
          latitude: '31.5',
          longitude: '74.3',
        ));
    expect(a.calls.single.method, 'PATCH');
    expect(a.calls.single.path, '/customer/addresses/ad1');
    expect((a.calls.single.body as Map)['addressLine'], '9 New Rd');
  });

  test('searchCaregivers GETs /caregivers and drops null query params',
      () async {
    final a = RecordingAdapter((o) => (
          200,
          {'items': <dynamic>[], 'page': 1, 'limit': 20, 'total': 0}
        ));
    await apiWith(a)
        .searchCaregivers(page: 1, specialty: Specialty.physiotherapy);
    final call = a.calls.single;
    expect(call.method, 'GET');
    expect(call.path, '/caregivers');
    expect(call.query['specialty'], 'PHYSIOTHERAPY');
    expect(call.query['page'], 1);
    expect(call.query.containsKey('city'), isFalse); // null dropped
    expect(call.query.containsKey('limit'), isFalse);
  });

  test('caregiversNearby sends lat/lng/limit', () async {
    final a = RecordingAdapter((o) => (
          200,
          {'items': <dynamic>[], 'page': 1, 'limit': 20, 'total': 0}
        ));
    await apiWith(a).caregiversNearby(31.5, 74.3);
    final call = a.calls.single;
    expect(call.path, '/caregivers/nearby');
    expect(call.query['lat'], 31.5);
    expect(call.query['lng'], 74.3);
    expect(call.query['limit'], 20);
  });

  test('createBooking POSTs /customer/bookings', () async {
    final a = RecordingAdapter((o) => (
          201,
          _bookingDetailJson(),
        ));
    final b = await apiWith(a).createBooking(const CreateBookingInput(
      patientId: 'p1',
      caregiverId: 'cg1',
      addressId: 'ad1',
      type: BookingType.single,
      startDate: '2024-02-01',
      endDate: '2024-02-01',
      timeWindowStart: '09:00',
      timeWindowEnd: '11:00',
    ));
    expect(b.booking.id, 'bk1');
    expect(a.calls.single.method, 'POST');
    expect(a.calls.single.path, '/customer/bookings');
    final body = a.calls.single.body as Map;
    expect(body['type'], 'SINGLE');
    expect(body['patientId'], 'p1');
  });

  test('cancelBooking PATCHes with a reason when given', () async {
    final a = RecordingAdapter((o) => (200, _bookingDetailJson()));
    await apiWith(a).cancelBooking('bk1', reason: 'Changed plans');
    expect(a.calls.single.method, 'PATCH');
    expect(a.calls.single.path, '/customer/bookings/bk1/cancel');
    expect((a.calls.single.body as Map)['reason'], 'Changed plans');
  });

  test('reviewVisit POSTs /customer/visits/:id/review', () async {
    final a = RecordingAdapter((o) => (
          201,
          {
            'id': 'r1',
            'visitId': 'v1',
            'customerId': 'cu1',
            'caregiverId': 'cg1',
            'rating': 5,
            'comment': 'Great',
            'createdAt': 't',
            'updatedAt': 't',
          }
        ));
    final r =
        await apiWith(a).reviewVisit('v1', const ReviewInput(rating: 5, comment: 'Great'));
    expect(r.rating, 5);
    expect(a.calls.single.method, 'POST');
    expect(a.calls.single.path, '/customer/visits/v1/review');
    expect((a.calls.single.body as Map)['rating'], 5);
  });

  test('initiatePayment POSTs method wire value and parses the cash shape',
      () async {
    final a = RecordingAdapter((o) => (
          201,
          {
            'id': 'pay1',
            'visitId': 'v1',
            'method': 'CASH',
            'status': 'PENDING',
            'amount': 150000,
            'commissionAmount': 15000,
            'caregiverAmount': 135000,
            'createdAt': 't',
            'updatedAt': 't',
          }
        ));
    final res = await apiWith(a)
        .initiatePayment(visitId: 'v1', method: PaymentMethod.cash);
    expect(res.requiresCheckout, isFalse);
    expect(a.calls.single.path, '/customer/payments');
    expect((a.calls.single.body as Map)['method'], 'CASH');
  });

  test('sos POSTs /sos', () async {
    final a = RecordingAdapter((o) => (
          201,
          {
            'incident': {
              'id': 'i1',
              'reportedById': 'cu1',
              'source': 'SOS',
              'description': 'x',
              'priority': 'CRITICAL',
              'status': 'OPEN',
              'createdAt': 't',
              'updatedAt': 't',
            },
            'notifiedAdmins': 1,
            'notifiedContacts': 0,
          }
        ));
    final res = await apiWith(a).sos(visitId: 'v1', note: 'help');
    expect(res.incident.source, 'SOS');
    expect(a.calls.single.path, '/sos');
    expect((a.calls.single.body as Map)['visitId'], 'v1');
  });

  test('markNotificationsRead POSTs ids and returns the updated count',
      () async {
    final a = RecordingAdapter((o) => (200, {'updated': 3}));
    final n = await apiWith(a).markNotificationsRead(ids: ['n1', 'n2', 'n3']);
    expect(n, 3);
    expect(a.calls.single.method, 'POST');
    expect(a.calls.single.path, '/notifications/read');
    expect((a.calls.single.body as Map)['ids'], ['n1', 'n2', 'n3']);
  });

  test('medicalOrderPdf GETs bytes from the pdf route', () async {
    final a = RecordingAdapter((o) => (200, null));
    await apiWith(a).medicalOrderPdf('v1', 'mo1');
    expect(a.calls.single.method, 'GET');
    expect(a.calls.single.path, '/customer/visits/v1/medical-orders/mo1/pdf');
  });

  test('a DioException is unwrapped into an ApiError with the status',
      () async {
    final a = RecordingAdapter((o) => (404, {'message': 'Not found'}));
    await expectLater(
      apiWith(a).getPatient('missing'),
      throwsA(isA<ApiError>()
          .having((e) => e.status, 'status', 404)
          .having((e) => e.message, 'message', 'Not found')),
    );
  });
}

Map<String, dynamic> _bookingDetailJson() => {
      'id': 'bk1',
      'customerId': 'cu1',
      'patientId': 'p1',
      'caregiverId': 'cg1',
      'addressId': 'ad1',
      'type': 'SINGLE',
      'startDate': '2024-02-01',
      'endDate': '2024-02-01',
      'timeWindowStart': '09:00',
      'timeWindowEnd': '11:00',
      'serviceType': 'NURSING',
      'rateSnapshot': 150000,
      'discountAmount': 0,
      'status': 'REQUESTED',
      'respondBy': 't',
      'createdAt': 't',
      'updatedAt': 't',
      'visits': <dynamic>[],
      'patient': {'id': 'p1', 'name': 'Dadi', 'relationship': 'SELF'},
      'address': {
        'id': 'ad1',
        'userId': 'cu1',
        'addressLine': '12 Mall Rd',
        'city': 'Lahore',
        'latitude': '31.5',
        'longitude': '74.3',
        'createdAt': 't',
        'updatedAt': 't',
      },
      'caregiver': {'id': 'cg1', 'specialty': 'NURSING', 'userId': 'cgu1'},
      'prescriptions': <dynamic>[],
    };
