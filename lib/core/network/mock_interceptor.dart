import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../shared/widgets/prescription_pdf_builder.dart';

/// Build-flag-gated fixture layer for the UI redesign.
///
/// Registered on the role Dios **only** when `Env.mockData` is true
/// (`--dart-define=MOCK_DATA=true`), ahead of the auth interceptor, so a mocked
/// request is short-circuited before any token refresh can run.
///
/// It resolves requests with fixture JSON instead of hitting the network, which
/// means the real domain models still do the parsing — every `fromJson`,
/// `fromWire` and nested relation runs exactly as it does against the live API.
/// Any path without a fixture is passed through untouched, so unmocked calls
/// still reach the backend.
///
/// To remove the layer: delete this file and the single `if (Env.mockData)`
/// line in `dio_client.dart` (plus `Env.mockData` in `core/config/env.dart`).
class MockInterceptor extends Interceptor {
  MockInterceptor({this.latency = const Duration(milliseconds: 220)});

  /// Artificial round-trip delay so loading/skeleton states stay visible.
  final Duration latency;

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    final data = _fixture(
      options.method.toUpperCase(),
      _normalizedPath(options.path),
      options.queryParameters,
      options.data,
    );

    // No fixture for this route — let it hit the real API.
    if (data == null) {
      handler.next(options);
      return;
    }

    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (data is Uint8List) {
      handler.resolve(
        Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          statusMessage: 'OK (MOCK_DATA)',
          headers: Headers.fromMap({
            Headers.contentTypeHeader: ['application/pdf'],
          }),
          data: data,
        ),
      );
      return;
    }
    handler.resolve(
      Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        statusMessage: 'OK (MOCK_DATA)',
        headers: Headers.fromMap({
          Headers.contentTypeHeader: [Headers.jsonContentType],
        }),
        // Round-tripped through JSON so the runtime types the models cast to
        // (`Map<String, dynamic>`, `List<dynamic>`, `int`) are exactly what a
        // real decoded response would carry.
        data: jsonDecode(jsonEncode(data)),
      ),
    );
  }

  /// The path portion as the backend sees it: Dio's `baseUrl` already ends in
  /// `/api/v1`, so fixtures match on what follows it.
  static String _normalizedPath(String raw) {
    var p = raw;
    if (p.startsWith('http://') || p.startsWith('https://')) {
      p = Uri.parse(p).path;
    }
    final i = p.indexOf('/api/v1');
    if (i >= 0) p = p.substring(i + '/api/v1'.length);
    if (!p.startsWith('/')) p = '/$p';
    if (p.length > 1 && p.endsWith('/')) p = p.substring(0, p.length - 1);
    return p;
  }
}

// ===========================================================================
// Router
// ===========================================================================

final _reCgVisit = RegExp(r'^/caregiver/visits/([^/]+)$');
final _reCgVisitOrders = RegExp(r'^/caregiver/visits/([^/]+)/medical-orders$');
final _reCuVisit = RegExp(r'^/customer/visits/([^/]+)$');
final _reCuVisitLocation = RegExp(r'^/customer/visits/([^/]+)/location$');
final _reCuVisitOrders = RegExp(r'^/customer/visits/([^/]+)/medical-orders$');
final _reCuBooking = RegExp(r'^/customer/bookings/([^/]+)$');
final _reCuPayment = RegExp(r'^/customer/payments/([^/]+)$');
final _reCuPatient = RegExp(r'^/customer/patients/([^/]+)$');
final _reCuAddress = RegExp(r'^/customer/addresses/([^/]+)$');
final _reCaregiver = RegExp(r'^/caregivers/([^/]+)$');
final _reChatMessages = RegExp(r'^/chat/conversations/([^/]+)/messages$');
final _reChatRead = RegExp(r'^/chat/conversations/([^/]+)/read$');
final _reBookingMessages = RegExp(r'^/bookings/([^/]+)/messages$');
final _reBookingRead = RegExp(r'^/bookings/([^/]+)/messages/read$');
final _reBookingMessage = RegExp(r'^/bookings/([^/]+)/messages/([^/]+)$');
final _reMedicalOrderPdf = RegExp(r'^/(?:caregiver|customer)/visits/([^/]+)/medical-orders/([^/]+)/pdf$');
final _rePrescriptionUrl = RegExp(r'^/(?:caregiver|customer)/bookings/([^/]+)/prescriptions/([^/]+)$');
final _reCgDocUrl = RegExp(r'^/caregiver/documents/([^/]+)/url$');
final _reReaction = RegExp(r'^/bookings/([^/]+)/messages/([^/]+)/reactions$');

/// Returns the fixture body for [method] + [path], or null to pass through.
Object? _fixture(
  String method,
  String path,
  Map<String, dynamic> q,
  Object? body,
) {
  if (method == 'GET') {
    switch (path) {
      // ---- identity -------------------------------------------------------
      case '/customer/me':
        return _me;

      // ---- caregiver: profile & availability ------------------------------
      case '/caregiver/profile':
        return _cgProfile;
      case '/caregiver/availability':
        return _cgAvailability;
      case '/caregiver/service-areas':
        return _cgServiceAreas;

      // ---- caregiver: work ------------------------------------------------
      case '/caregiver/visits':
        return _page(_cgVisitsFiltered(q), q);
      case '/caregiver/bookings':
        return _page(_cgBookingsFiltered(q), q);

      // ---- caregiver: money ----------------------------------------------
      case '/caregiver/earnings':
        return _cgEarnings;
      case '/caregiver/payouts':
        return _page(_filterByStatus(_cgPayouts, q), q);
      case '/caregiver/payout-accounts':
        return _cgPayoutAccounts;

      // ---- caregiver: safety ---------------------------------------------
      case '/caregiver/safety-reports':
        return _safetyReports;

      // ---- customer: profile data -----------------------------------------
      case '/customer/patients':
        return _cuPatients;
      case '/customer/addresses':
        return _cuAddresses;
      case '/customer/emergency-contacts':
        return _cuEmergencyContacts;

      // ---- customer: directory --------------------------------------------
      case '/caregivers':
        return _page(_directoryFiltered(q), q);
      case '/caregivers/nearby':
        return _page(_nearbyFiltered(q), q);
      case '/promos/quote':
        return _promoQuote(q);

      // ---- customer: bookings, payments -----------------------------------
      case '/customer/bookings':
        return _page(_cuBookingsFiltered(q), q);
      case '/customer/payments':
        return _page(_filterByStatus(_cuPayments, q), q);

      // ---- shared ---------------------------------------------------------
      case '/notifications':
        return _page(_notificationsFiltered(q), q);
      case '/notifications/preferences':
        return _notificationPrefs;
      case '/disputes':
        return _disputes;
      case '/chat/conversations':
        return _conversationsJson();
    }

    final cgVisit = _reCgVisit.firstMatch(path)?.group(1);
    if (cgVisit != null) return _detailFor(_cgAppointments, cgVisit);

    final cgOrders = _reCgVisitOrders.firstMatch(path)?.group(1);
    if (cgOrders != null) return _medicalOrdersFor(cgOrders);

    final cuVisit = _reCuVisit.firstMatch(path)?.group(1);
    if (cuVisit != null) return _detailFor(_cuAppointments, cuVisit);

    final enRoute = _reCuVisitLocation.firstMatch(path)?.group(1);
    if (enRoute != null) return _visitLocation(enRoute);

    final cuOrders = _reCuVisitOrders.firstMatch(path)?.group(1);
    if (cuOrders != null) return _medicalOrdersFor(cuOrders);

    final pdfMatch = _reMedicalOrderPdf.firstMatch(path);
    if (pdfMatch != null) {
      return _generateMedicalOrderPdf(pdfMatch.group(1)!, pdfMatch.group(2)!);
    }

    final prescUrlMatch = _rePrescriptionUrl.firstMatch(path);
    if (prescUrlMatch != null) {
      return {
        'url': 'https://images.unsplash.com/photo-1584515979956-d9f6e5d09982?auto=format&fit=crop&w=800&q=80',
        'mimeType': 'application/pdf',
      };
    }

    final cgDocUrlMatch = _reCgDocUrl.firstMatch(path);
    if (cgDocUrlMatch != null) {
      return {
        'url': 'https://images.unsplash.com/photo-1584515979956-d9f6e5d09982?auto=format&fit=crop&w=800&q=80',
        'mimeType': 'application/pdf',
      };
    }

    final cuBooking = _reCuBooking.firstMatch(path)?.group(1);
    if (cuBooking != null) return _cuBookingDetail(cuBooking);

    final cuPayment = _reCuPayment.firstMatch(path)?.group(1);
    if (cuPayment != null) return _pick(_cuPayments, cuPayment);

    final patient = _reCuPatient.firstMatch(path)?.group(1);
    if (patient != null) return _pick(_cuPatients, patient);

    final address = _reCuAddress.firstMatch(path)?.group(1);
    if (address != null) return _pick(_cuAddresses, address);

    final caregiver = _reCaregiver.firstMatch(path)?.group(1);
    if (caregiver != null) return _publicCaregiver(caregiver);

    final thread = _reChatMessages.firstMatch(path)?.group(1);
    if (thread != null) return _page(_chatThread(thread), q);

    final bookingThread = _reBookingMessages.firstMatch(path)?.group(1);
    if (bookingThread != null) return _page(_bookingMessages(bookingThread), q);

    return null;
  }

  // A few harmless writes, so toggles and "mark read" don't error out while
  // the rest of the app is on fixtures. Every other mutation passes through.
  final map = body is Map ? body : const <String, dynamic>{};
  if (method == 'PUT' && path == '/caregiver/available-now') {
    final on = map['available'] == true;
    return {
      'acceptingImmediate': on,
      'availableNow': on,
      'locationUpdatedAt': _minutesAgo(2),
    };
  }
  if (method == 'PATCH' && path == '/caregiver/location') {
    return <String, dynamic>{};
  }
  if (method == 'POST' && path == '/notifications/read') {
    final ids = map['ids'];
    return {'updated': ids is List ? ids.length : _notifications.length};
  }
  if (method == 'PATCH') {
    final read = _reChatRead.firstMatch(path)?.group(1);
    if (read != null) return _markConversationRead(read);
    final bookingRead = _reBookingRead.firstMatch(path)?.group(1);
    if (bookingRead != null) {
      return {'updated': _bookingMessages(bookingRead).length};
    }
    if (path == '/customer/me') {
      if (map.containsKey('fullName') && map['fullName'] != null) {
        _me['fullName'] = map['fullName'];
      }
      if (map.containsKey('email')) {
        _me['email'] = map['email'];
      }
      if (map.containsKey('preferredLanguage') && map['preferredLanguage'] != null) {
        _me['preferredLanguage'] = map['preferredLanguage'];
      }
      return {
        'id': _me['id'] ?? 'mock-user-cu',
        'role': 'CUSTOMER',
        'fullName': _me['fullName'] ?? 'Sara Khan',
        'email': _me['email'],
        'preferredLanguage': _me['preferredLanguage'] ?? 'EN',
        'phone': _me['phone'] ?? '+923001234567',
      };
    }
    if (path.startsWith('/customer/patients/')) {
      final pid = path.split('/').last;
      return {
        'id': pid,
        'name': map['name'] ?? 'Demo Patient',
        'relationship': map['relationship'] ?? 'Self',
        'gender': map['gender'] ?? 'OTHER',
        'dateOfBirth': map['dateOfBirth'] ?? '1990-01-01',
        'medicalContext': map['medicalContext'],
      };
    }
    if (path.startsWith('/customer/addresses/')) {
      final aid = path.split('/').last;
      return {
        'id': aid,
        'label': map['label'] ?? 'Home',
        'addressLine': map['addressLine'] ?? '123 Main St',
        'city': map['city'] ?? 'Lahore',
        'latitude': map['latitude'] ?? '31.5204',
        'longitude': map['longitude'] ?? '74.3587',
      };
    }
    if (path.contains('/customer/bookings/') && path.endsWith('/cancel')) {
      final parts = path.split('/');
      final bid = parts.length > 3 ? parts[3] : 'booking-1';
      return {'id': bid, 'status': 'CANCELLED'};
    }
    if (path.contains('/customer/bookings/') && path.endsWith('/reschedule')) {
      final parts = path.split('/');
      final bid = parts.length > 3 ? parts[3] : 'booking-1';
      return {'id': bid, 'status': 'CONFIRMED'};
    }
    if (path == '/caregiver/profile') {
      return _cgProfile;
    }
  }
  if (method == 'POST') {
    final reaction = _reReaction.firstMatch(path);
    if (reaction != null) return _toggleReaction(reaction.group(2)!, map);
    final send = _reBookingMessages.firstMatch(path)?.group(1);
    if (send != null) return _sendChatMessage(send, map);
    if (path == '/notifications/devices' ||
        path == '/notifications/devices/remove') {
      return <String, dynamic>{'success': true};
    }

    // Caregiver visit lifecycle
    if (path.contains('/caregiver/visits/') && path.endsWith('/en-route')) {
      return {'status': 'EN_ROUTE', 'enRouteAt': DateTime.now().toIso8601String()};
    }
    if (path.contains('/caregiver/visits/') && path.endsWith('/check-in')) {
      return {'status': 'IN_PROGRESS', 'checkInAt': DateTime.now().toIso8601String(), 'checkInMethod': 'GPS'};
    }
    if (path.contains('/caregiver/visits/') && path.endsWith('/check-out')) {
      return {'status': 'COMPLETED', 'checkOutAt': DateTime.now().toIso8601String(), 'checkOutMethod': 'GPS'};
    }
    if (path.contains('/caregiver/visits/') && path.endsWith('/note')) {
      final parts = path.split('/');
      final vid = parts.length > 3 ? parts[3] : 'cg-visit-1';
      return {
        'id': 'mock-note-new',
        'visitId': vid,
        'caregiverId': 'cg-1',
        'summary': map['summary'] ?? 'Patient is resting comfortably.',
        'submittedAt': DateTime.now().toIso8601String(),
      };
    }
    if (path.contains('/caregiver/visits/') && path.endsWith('/location')) {
      return <String, dynamic>{'success': true};
    }
    if (path == '/customer/patients') {
      return {
        'id': 'patient-new-${DateTime.now().millisecondsSinceEpoch}',
        'name': map['name'] ?? 'Demo Patient',
        'relationship': map['relationship'] ?? 'Self',
        'gender': map['gender'] ?? 'OTHER',
        'dateOfBirth': map['dateOfBirth'] ?? '1990-01-01',
        'medicalContext': map['medicalContext'],
        'createdAt': DateTime.now().toIso8601String(),
      };
    }
    if (path == '/customer/addresses') {
      return {
        'id': 'addr-new-${DateTime.now().millisecondsSinceEpoch}',
        'label': map['label'] ?? 'Home',
        'addressLine': map['addressLine'] ?? '123 Main St',
        'city': map['city'] ?? 'Lahore',
        'latitude': map['latitude'] ?? '31.5204',
        'longitude': map['longitude'] ?? '74.3587',
      };
    }
    if (path == '/customer/emergency-contacts') {
      return {
        'id': 'contact-new-${DateTime.now().millisecondsSinceEpoch}',
        'name': map['name'] ?? 'Contact',
        'phone': map['phone'] ?? '+923001234567',
        'relationship': map['relationship'] ?? 'Family',
      };
    }
    if (path == '/customer/bookings') {
      final first = _cuAppointments.isNotEmpty
          ? Map<String, dynamic>.from(_cuAppointments.first as Map)
          : <String, dynamic>{};
      return Map<String, dynamic>.from(first)
        ..['id'] = 'booking-new-${DateTime.now().millisecondsSinceEpoch}';
    }
    if (path.contains('/customer/visits/') && path.endsWith('/review')) {
      return {
        'id': 'mock-review-new',
        'rating': map['rating'] ?? 5,
        'comment': map['comment'] ?? '',
        'createdAt': DateTime.now().toIso8601String(),
      };
    }
    if (path == '/disputes') {
      return {
        'id': 'dispute-new-${DateTime.now().millisecondsSinceEpoch}',
        'status': 'OPEN',
        'reason': map['reason'] ?? 'OTHER',
        'description': map['description'] ?? '',
        'createdAt': DateTime.now().toIso8601String(),
      };
    }
    final createOrderMatch = _reCgVisitOrders.firstMatch(path);
    if (createOrderMatch != null) {
      final visitId = createOrderMatch.group(1)!;
      final newId = 'mo_${DateTime.now().millisecondsSinceEpoch}';
      final newOrder = <String, dynamic>{
        'id': newId,
        'visitId': visitId,
        'doctorId': 'cg_1002',
        'patientId': 'pt_c2',
        'diagnosis': map['diagnosis'] ?? 'Clinical Diagnosis',
        'medicines': [
          if (map['medicines'] is List)
            for (final m in map['medicines'] as List)
              if (m is Map)
                {
                  'name': m['name'] ?? '',
                  'dosage': m['dosage'],
                  'frequency': m['frequency'],
                  'duration': m['duration'],
                  'instructions': m['instructions'],
                }
        ],
        'labTests': [
          if (map['labTests'] is List)
            for (final t in map['labTests'] as List)
              if (t is Map)
                {
                  'name': t['name'] ?? '',
                  'instructions': t['instructions'],
                }
        ],
        'createdAt': DateTime.now().toIso8601String(),
      };
      _saveMedicalOrder(visitId, newOrder);
      return newOrder;
    }
    if (path == '/caregiver/documents') {
      return {
        'id': 'doc-new-${DateTime.now().millisecondsSinceEpoch}',
        'type': map['type'] ?? 'CNIC',
        'status': 'PENDING',
        'createdAt': DateTime.now().toIso8601String(),
      };
    }
    if (path == '/caregiver/photo') {
      return {
        'photoUrl':
            'https://images.unsplash.com/photo-1594824813583-b7787f7b243b?w=400',
      };
    }
    if (path == '/caregiver/availability/blocks') {
      return {
        'id': 'block-new-${DateTime.now().millisecondsSinceEpoch}',
        'startDate': map['startDate'] ?? '',
        'endDate': map['endDate'] ?? '',
        'reason': map['reason'] ?? '',
      };
    }
    if (path == '/caregiver/payout-accounts') {
      return {
        'id': 'payout-acct-new',
        'bankName': map['bankName'] ?? 'HBL',
        'accountNumber': map['accountNumber'] ?? '1234567890',
        'accountTitle': map['accountTitle'] ?? 'Caregiver',
        'isDefault': true,
      };
    }
    if (path == '/caregiver/payouts/request') {
      return {
        'id': 'payout-req-new',
        'amount': map['amount'] ?? 500000,
        'status': 'PENDING',
        'requestedAt': DateTime.now().toIso8601String(),
      };
    }
    if (path == '/sos') {
      return <String, dynamic>{'status': 'DISPATCHED'};
    }
  }
  if (method == 'DELETE') {
    final del = _reBookingMessage.firstMatch(path);
    if (del != null) return _deleteChatMessage(del.group(1)!, del.group(2)!);
    if (path.startsWith('/customer/emergency-contacts/') ||
        path.startsWith('/customer/patients/') ||
        path.startsWith('/customer/addresses/') ||
        path.startsWith('/caregiver/documents/') ||
        path.startsWith('/caregiver/availability/blocks/') ||
        path.startsWith('/caregiver/payout-accounts/')) {
      return <String, dynamic>{'success': true};
    }
  }
  if (method == 'PATCH' && path == '/notifications/preferences') {
    final channel = map['channel'];
    final enabled = map['enabled'] == true;
    return [
      for (final p in _notificationPrefs)
        if (p['channel'] == channel)
          {'channel': p['channel'], 'enabled': enabled}
        else
          p,
    ];
  }

  // ---- auth ---------------------------------------------------------------
  // Mock mode is for offline design/QA review, so sign-in must not depend on a
  // real SMS: any phone + any 6-digit code is accepted and issues mock tokens.
  if (method == 'POST') {
    switch (path) {
      case '/auth/otp/request':
      case '/auth/signup':
        return <String, dynamic>{};
      case '/auth/otp/verify':
      case '/auth/signup/verify':
      case '/auth/refresh':
        return _tokens;
      case '/auth/logout':
        return <String, dynamic>{};
    }
  }

  return null;
}

/// Mock token pair. The JWT-looking strings are inert placeholders — they are
/// never sent anywhere real, because every mocked route resolves locally.
const Map<String, dynamic> _tokens = {
  'accessToken': 'mock.access.token',
  'refreshToken': 'mock.refresh.token',
};

// ===========================================================================
// Query helpers
// ===========================================================================

int? _qInt(Map<String, dynamic> q, String key) {
  final v = q[key];
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

String? _qStr(Map<String, dynamic> q, String key) => q[key]?.toString();

Map<String, dynamic> _page(List<Map<String, dynamic>> items, Map<String, dynamic> q) {
  final page = _qInt(q, 'page') ?? 1;
  final limit = _qInt(q, 'limit') ?? 20;
  final start = (page - 1) * limit;
  final from = start < 0 ? 0 : (start > items.length ? items.length : start);
  final toRaw = from + limit;
  final to = toRaw > items.length ? items.length : toRaw;
  return {
    'items': items.sublist(from, to),
    'page': page,
    'limit': limit,
    'total': items.length,
  };
}

List<Map<String, dynamic>> _filterByStatus(
  List<Map<String, dynamic>> rows,
  Map<String, dynamic> q,
) {
  final status = _qStr(q, 'status');
  if (status == null) return rows;
  return [for (final r in rows) if (r['status'] == status) r];
}

/// The row whose `id` matches, else the first row with its id swapped in (so a
/// deep link to an id outside the fixture set still renders a full screen).
Map<String, dynamic>? _pick(List<Map<String, dynamic>> rows, String id) {
  if (rows.isEmpty) return null;
  for (final r in rows) {
    if (r['id'] == id) return r;
  }
  return {...rows.first, 'id': id};
}

// ===========================================================================
// Date / time helpers — everything is relative to "now", so fixtures are
// always current (today's visits really are today).
// ===========================================================================

final DateTime _now = DateTime.now();

String _two(int v) => v < 10 ? '0$v' : '$v';

/// `YYYY-MM-DD`, [days] from today.
String _day(int days) {
  final d = DateTime(_now.year, _now.month, _now.day + days);
  return '${d.year}-${_two(d.month)}-${_two(d.day)}';
}

/// ISO-8601 (UTC, as the backend serialises) for `now + delta`.
String _iso(Duration delta) => _now.add(delta).toUtc().toIso8601String();

String _daysAgo(int days) => _iso(Duration(days: -days));
String _inDays(int days) => _iso(Duration(days: days));
String _minutesAgo(int m) => _iso(Duration(minutes: -m));
String _inMinutes(int m) => _iso(Duration(minutes: m));
String _inHours(int h) => _iso(Duration(hours: h));

/// `HH:mm` for `now + delta`, rounded down to a quarter hour.
String _hm(Duration delta) {
  final d = _now.add(delta);
  return '${_two(d.hour)}:${_two(d.minute - d.minute % 15)}';
}

String _shift(String iso, Duration d) =>
    (DateTime.tryParse(iso) ?? _now).add(d).toUtc().toIso8601String();

// ===========================================================================
// Row builders
// ===========================================================================

Map<String, dynamic> _visit({
  required String id,
  required String bookingId,
  required String date,
  required String start,
  required String end,
  required String status,
  String? enRouteAt,
  String? checkInAt,
  String? checkOutAt,
  String lat = '31.47320',
  String lng = '74.40830',
  required String createdAt,
  required String updatedAt,
}) =>
    {
      'id': id,
      'bookingId': bookingId,
      'scheduledDate': date,
      'timeWindowStart': start,
      'timeWindowEnd': end,
      'status': status,
      'enRouteAt': enRouteAt,
      'checkInAt': checkInAt,
      'checkOutAt': checkOutAt,
      'checkInMethod': checkInAt == null ? null : 'GPS',
      'checkOutMethod': checkOutAt == null ? null : 'OTP',
      'checkInLat': checkInAt == null ? null : lat,
      'checkInLng': checkInAt == null ? null : lng,
      'checkOutLat': checkOutAt == null ? null : lat,
      'checkOutLng': checkOutAt == null ? null : lng,
      'rescheduledFromId': null,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };

Map<String, dynamic> _booking({
  required String id,
  required String customerId,
  required String patientId,
  required String caregiverId,
  required String addressId,
  required String status,
  required String serviceType,
  required int rate,
  required String startDate,
  required String endDate,
  required String start,
  required String end,
  String type = 'SINGLE',
  List<int>? weekdays,
  String? respondBy,
  int discountAmount = 0,
  String? promoCodeId,
  String? cancelledAt,
  String? cancelledById,
  String? cancelReason,
  required String createdAt,
  required String updatedAt,
}) =>
    {
      'id': id,
      'customerId': customerId,
      'patientId': patientId,
      'caregiverId': caregiverId,
      'addressId': addressId,
      'type': type,
      'recurrenceRule': weekdays == null
          ? null
          : {
              'weekdays': weekdays,
              'startDate': startDate,
              'endDate': endDate,
            },
      'startDate': startDate,
      'endDate': endDate,
      'timeWindowStart': start,
      'timeWindowEnd': end,
      'serviceType': serviceType,
      'rateSnapshot': rate,
      'promoCodeId': promoCodeId,
      'discountAmount': discountAmount,
      'status': status,
      'respondBy': respondBy ?? _shift(createdAt, const Duration(hours: 2)),
      'cancelledAt': cancelledAt,
      'cancelledById': cancelledById,
      'cancelReason': cancelReason,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };

Map<String, dynamic> _address({
  required String id,
  required String userId,
  required String label,
  required String line,
  required String city,
  required String lat,
  required String lng,
}) =>
    {
      'id': id,
      'userId': userId,
      'label': label,
      'addressLine': line,
      'city': city,
      'latitude': lat,
      'longitude': lng,
      'createdAt': _daysAgo(240),
      'updatedAt': _daysAgo(40),
    };

Map<String, dynamic> _patient({
  required String id,
  required String ownerUserId,
  required String name,
  required String relationship,
  required String dateOfBirth,
  required String gender,
  required String medicalContext,
}) =>
    {
      'id': id,
      'ownerUserId': ownerUserId,
      'name': name,
      'relationship': relationship,
      'dateOfBirth': dateOfBirth,
      'gender': gender,
      'medicalContext': medicalContext,
      'createdAt': _daysAgo(220),
      'updatedAt': _daysAgo(18),
    };

Map<String, dynamic> _patientRef(Map<String, dynamic> p) => {
      'id': p['id'],
      'name': p['name'],
      'relationship': p['relationship'],
    };

Map<String, dynamic> _person({
  required String id,
  required String fullName,
  required String phone,
}) =>
    {'id': id, 'fullName': fullName, 'phone': phone};

Map<String, dynamic> _prescription({
  required String id,
  required String bookingId,
  required String uploadedById,
  String mimeType = 'application/pdf',
  int sizeBytes = 184320,
  required String createdAt,
}) =>
    {
      'id': id,
      'bookingId': bookingId,
      'uploadedById': uploadedById,
      'fileKey': 'prescriptions/$bookingId/$id.pdf',
      'mimeType': mimeType,
      'sizeBytes': sizeBytes,
      'createdAt': createdAt,
    };

Map<String, dynamic> _note({
  required String visitId,
  required String caregiverId,
  required String summary,
  required String submittedAt,
}) =>
    {
      'id': 'vn_$visitId',
      'visitId': visitId,
      'caregiverId': caregiverId,
      'summary': summary,
      'submittedAt': submittedAt,
    };

Map<String, dynamic> _review({
  required String visitId,
  required String customerId,
  required String caregiverId,
  required int rating,
  required String comment,
  required String createdAt,
}) =>
    {
      'id': 'rv_$visitId',
      'visitId': visitId,
      'customerId': customerId,
      'caregiverId': caregiverId,
      'rating': rating,
      'comment': comment,
      'createdAt': createdAt,
      'updatedAt': createdAt,
    };

/// `VisitPaymentSummary` — the trimmed payment carried on a visit detail.
Map<String, dynamic> _visitPayment({
  required String id,
  required String method,
  required String status,
  required int amount,
  String? paidAt,
  String? customerConfirmedAt,
  String? caregiverConfirmedAt,
}) =>
    {
      'id': id,
      'method': method,
      'status': status,
      'amount': amount,
      'caregiverAmount': (amount * 0.85).round(),
      'paidAt': paidAt,
      'customerConfirmedAt': customerConfirmedAt,
      'caregiverConfirmedAt': caregiverConfirmedAt,
    };

const _visitFlow = <String>[
  'REQUESTED',
  'CONFIRMED',
  'EN_ROUTE',
  'CHECKED_IN',
  'IN_PROGRESS',
  'CHECKED_OUT',
  'COMPLETED',
];

/// Plausible `VisitStatusHistory` rows for the visit's current status.
List<Map<String, dynamic>> _history(
  Map<String, dynamic> v,
  String bookedAt,
  String customerId,
  String caregiverUserId,
) {
  final status = v['status'] as String;
  final id = v['id'] as String;
  final rows = <Map<String, dynamic>>[];

  void add(String? from, String to, String at, String actor) {
    rows.add({
      'id': 'vsh_${id}_${rows.length}',
      'visitId': id,
      'fromStatus': from,
      'toStatus': to,
      'actorId': actor,
      'at': at,
    });
  }

  if (status == 'CANCELLED' || status == 'DECLINED') {
    add(null, 'REQUESTED', bookedAt, customerId);
    add('REQUESTED', status, v['updatedAt'] as String,
        status == 'CANCELLED' ? customerId : caregiverUserId);
    return rows;
  }

  final end = _visitFlow.indexOf(status);
  String? prev;
  for (var i = 0; i <= end; i++) {
    final step = _visitFlow[i];
    final at = switch (step) {
      'REQUESTED' => bookedAt,
      'CONFIRMED' => v['createdAt'] as String,
      'EN_ROUTE' => (v['enRouteAt'] as String?) ?? v['createdAt'] as String,
      'CHECKED_IN' || 'IN_PROGRESS' =>
        (v['checkInAt'] as String?) ?? v['createdAt'] as String,
      _ => (v['checkOutAt'] as String?) ?? v['updatedAt'] as String,
    };
    add(prev, step, at, i == 0 ? customerId : caregiverUserId);
    prev = step;
  }
  return rows;
}

/// One visit with everything the list and detail payloads need, so both shapes
/// stay consistent with each other.
class _Appointment {
  _Appointment({
    required this.visit,
    required this.booking,
    required this.patient,
    required this.address,
    required this.customer,
    required this.caregiverUserId,
    this.caregiverRef,
    this.prescriptions = const [],
    this.note,
    this.review,
    this.payments = const [],
  });

  final Map<String, dynamic> visit;
  final Map<String, dynamic> booking;

  /// Full `PatientProfile` (the detail payloads carry this).
  final Map<String, dynamic> patient;
  final Map<String, dynamic> address;

  /// `{ id, phone, fullName }` of the booking's customer.
  final Map<String, dynamic> customer;
  final String caregiverUserId;

  /// `{ id, specialty, userId, user: { fullName }, … }` — customer side only.
  final Map<String, dynamic>? caregiverRef;
  final List<Map<String, dynamic>> prescriptions;
  final Map<String, dynamic>? note;
  final Map<String, dynamic>? review;
  final List<Map<String, dynamic>> payments;

  String get id => visit['id'] as String;
  String get bookingId => booking['id'] as String;
  String get date => visit['scheduledDate'] as String;
  String get status => visit['status'] as String;

  /// `GET /caregiver/visits` item: visit fields at the top level, with a
  /// `booking` carrying the trimmed patient and the address.
  Map<String, dynamic> get listItem => {
        ...visit,
        'booking': {
          ...booking,
          'patient': _patientRef(patient),
          'address': address,
        },
      };

  /// `GET /caregiver/visits/:id` and `GET /customer/visits/:id`.
  Map<String, dynamic> get detail => {
        ...visit,
        'booking': {
          ...booking,
          'patient': patient,
          'address': address,
          'prescriptions': prescriptions,
          'customer': customer,
        },
        'statusHistory':
            _history(visit, booking['createdAt'] as String, customer['id'] as String, caregiverUserId),
        'note': note,
        'review': review,
        'payments': payments,
      };
}

Map<String, dynamic>? _detailFor(List<_Appointment> all, String id) {
  if (all.isEmpty) return null;
  for (final a in all) {
    if (a.id == id) return a.detail;
  }
  final first = all.first.detail;
  return {...first, 'id': id};
}

/// Booking list rows, grouped from the appointments (newest booking first).
List<Map<String, dynamic>> _bookingRows(
  List<_Appointment> all, {
  bool withPatientAndAddress = true,
}) {
  final byBooking = <String, List<_Appointment>>{};
  for (final a in all) {
    byBooking.putIfAbsent(a.bookingId, () => <_Appointment>[]).add(a);
  }
  final rows = <Map<String, dynamic>>[];
  for (final group in byBooking.values) {
    final head = group.first;
    rows.add({
      ...head.booking,
      if (withPatientAndAddress) 'patient': _patientRef(head.patient),
      if (withPatientAndAddress) 'address': head.address,
      'visits': [for (final a in group) a.visit],
    });
  }
  rows.sort((a, b) =>
      (b['updatedAt'] as String).compareTo(a['updatedAt'] as String));
  return rows;
}

// ===========================================================================
// Identity (role-shared `GET /customer/me`)
// ===========================================================================

const _selfUserId = 'usr_self_01';
const _selfCaregiverId = 'cg_self_01';

final Map<String, dynamic> _me = {
  'id': _selfUserId,
  'phone': '+923001234567',
  'role': 'CUSTOMER',
  'fullName': 'Sana Tariq',
  'email': 'sana.tariq@example.com',
  'preferredLanguage': 'EN',
  'status': 'ACTIVE',
  // Present so the caregiver app (same endpoint, no `/caregiver/me` route)
  // lands on the approved caregiver shell rather than onboarding.
  'caregiverProfile': {
    'id': _selfCaregiverId,
    'verificationStatus': 'APPROVED',
  },
};

// ===========================================================================
// CAREGIVER FIXTURES
// ===========================================================================

final Map<String, dynamic> _cgProfile = {
  'id': _selfCaregiverId,
  'userId': _selfUserId,
  'cnic': '***********45-7',
  'licenseNumber': 'PNC-LHR-88217',
  'licenseBody': 'PNC',
  'pmdcExpiryDate': null,
  'pncExpiryDate': _day(420),
  'specialty': 'NURSING',
  'experienceYears': 7,
  'bio': 'Registered nurse with 7 years on medical-surgical and home-care '
      'wards. Post-operative wound care, IV therapy, diabetic foot care and '
      'stroke rehabilitation support. Fluent in Urdu, Punjabi and English.',
  'photoKey': null,
  'photoUrl': null,
  'serviceArea': {
    'cities': ['Lahore', 'Kasur'],
  },
  'ratePerVisit': 180000,
  'minRatePerVisit': 150000,
  'maxRatePerVisit': 260000,
  'commissionRateId': 'cr_nursing_01',
  'verificationStatus': 'APPROVED',
  'approvedAt': _daysAgo(300),
  'reverifyDueAt': _inDays(120),
  'strikeCount': 0,
  'ratingAverage': '4.82',
  'ratingCount': 126,
  'badge': 'GOLD',
  'createdAt': _daysAgo(312),
  'updatedAt': _daysAgo(3),
  'documents': [
    {
      'id': 'doc_01',
      'caregiverId': _selfCaregiverId,
      'type': 'LICENSE',
      'fileKey': 'caregivers/$_selfCaregiverId/pnc-license.pdf',
      'mimeType': 'application/pdf',
      'sizeBytes': 412677,
      'createdAt': _daysAgo(310),
      'url': null,
    },
    {
      'id': 'doc_02',
      'caregiverId': _selfCaregiverId,
      'type': 'CNIC_COPY',
      'fileKey': 'caregivers/$_selfCaregiverId/cnic.jpg',
      'mimeType': 'image/jpeg',
      'sizeBytes': 229104,
      'createdAt': _daysAgo(310),
      'url': null,
    },
    {
      'id': 'doc_03',
      'caregiverId': _selfCaregiverId,
      'type': 'CERTIFICATE',
      'fileKey': 'caregivers/$_selfCaregiverId/wound-care-certificate.pdf',
      'mimeType': 'application/pdf',
      'sizeBytes': 318290,
      'createdAt': _daysAgo(142),
      'url': null,
    },
  ],
  'credentialReviews': [
    {
      'id': 'cr_rev_02',
      'caregiverId': _selfCaregiverId,
      'reviewerId': 'usr_admin_01',
      'kind': 'PERIODIC',
      'decision': 'APPROVED',
      'reason': null,
      'decidedAt': _daysAgo(30),
    },
    {
      'id': 'cr_rev_01',
      'caregiverId': _selfCaregiverId,
      'reviewerId': 'usr_admin_01',
      'kind': 'INITIAL',
      'decision': 'APPROVED',
      'reason': 'PNC licence and CNIC verified.',
      'decidedAt': _daysAgo(300),
    },
  ],
  'commissionRate': {
    'id': 'cr_nursing_01',
    'category': 'NURSING',
    'percentage': '15.00',
    'effectiveFrom': _daysAgo(365),
    'createdAt': _daysAgo(365),
    'updatedAt': _daysAgo(365),
  },
  'acceptingImmediate': true,
  'availableNow': true,
};

final Map<String, dynamic> _cgAvailability = {
  'rules': [
    for (var day = 1; day <= 5; day++)
      {
        'id': 'av_rule_0$day',
        'caregiverId': _selfCaregiverId,
        'dayOfWeek': day,
        'startTime': '09:00',
        'endTime': '18:00',
      },
    {
      'id': 'av_rule_06',
      'caregiverId': _selfCaregiverId,
      'dayOfWeek': 6,
      'startTime': '10:00',
      'endTime': '14:00',
    },
  ],
  'blocks': [
    {
      'id': 'av_block_01',
      'caregiverId': _selfCaregiverId,
      'startDate': _day(12),
      'endDate': _day(14),
      'reason': 'Family wedding in Multan',
      'createdAt': _daysAgo(6),
    },
  ],
};

final List<Map<String, dynamic>> _cgServiceAreas = [
  {
    'id': 'sa_01',
    'caregiverId': _selfCaregiverId,
    'city': 'Lahore',
    'label': 'DHA & Cantt',
    'latitude': '31.47320',
    'longitude': '74.40830',
    'radiusMeters': 9000,
  },
  {
    'id': 'sa_02',
    'caregiverId': _selfCaregiverId,
    'city': 'Lahore',
    'label': 'Gulberg & Model Town',
    'latitude': '31.51680',
    'longitude': '74.34290',
    'radiusMeters': 7000,
  },
  {
    'id': 'sa_03',
    'caregiverId': _selfCaregiverId,
    'city': 'Kasur',
    'label': 'Kasur city',
    'latitude': '31.11870',
    'longitude': '74.44840',
    'radiusMeters': 12000,
  },
];

// ---- the caregiver's clients ---------------------------------------------

final _cuImran = _person(
    id: 'usr_cu_201', fullName: 'Imran Qureshi', phone: '+923214455661');
final _cuHira =
    _person(id: 'usr_cu_202', fullName: 'Hira Baig', phone: '+923008877221');
final _cuTariq = _person(
    id: 'usr_cu_203', fullName: 'Tariq Mehmood', phone: '+923334411778');
final _cuFatima =
    _person(id: 'usr_cu_204', fullName: 'Fatima Noor', phone: '+923451122990');
final _cuMehwish = _person(
    id: 'usr_cu_205', fullName: 'Mehwish Anwar', phone: '+923219988112');
final _cuShahzad = _person(
    id: 'usr_cu_206', fullName: 'Shahzad Alam', phone: '+923009911445');
final _cuKashif =
    _person(id: 'usr_cu_207', fullName: 'Kashif Raza', phone: '+923456677881');
final _cuOwais =
    _person(id: 'usr_cu_208', fullName: 'Owais Shah', phone: '+923018822334');
final _cuRabia =
    _person(id: 'usr_cu_209', fullName: 'Rabia Zaman', phone: '+923337766554');

final _ptNasreen = _patient(
  id: 'pt_201',
  ownerUserId: 'usr_cu_201',
  name: 'Nasreen Qureshi',
  relationship: 'FAMILY_MEMBER',
  dateOfBirth: '1958-02-14',
  gender: 'FEMALE',
  medicalContext:
      'Ischaemic stroke (Mar 2026) with left-side weakness. Hypertension, '
      'on amlodipine 5 mg. Needs assisted mobility, BP monitoring and '
      'physiotherapy follow-through.',
);
final _ptHira = _patient(
  id: 'pt_202',
  ownerUserId: 'usr_cu_202',
  name: 'Hira Baig',
  relationship: 'SELF',
  dateOfBirth: '1991-11-05',
  gender: 'FEMALE',
  medicalContext:
      'Day 9 after a laparoscopic appendectomy. Daily dressing change, '
      'wound inspection for signs of infection, temperature chart.',
);
final _ptRauf = _patient(
  id: 'pt_203',
  ownerUserId: 'usr_cu_203',
  name: 'Abdul Rauf Mehmood',
  relationship: 'FAMILY_MEMBER',
  dateOfBirth: '1952-06-30',
  gender: 'MALE',
  medicalContext:
      'Type 2 diabetes (16 yrs) with a grade-2 ulcer on the right heel. '
      'Insulin twice daily, fasting sugars 140-180 mg/dL. Dressing every '
      'other day; offloading advised.',
);
final _ptRehana = _patient(
  id: 'pt_204',
  ownerUserId: 'usr_cu_204',
  name: 'Rehana Noor',
  relationship: 'FAMILY_MEMBER',
  dateOfBirth: '1946-09-21',
  gender: 'FEMALE',
  medicalContext:
      'Advanced osteoarthritis, limited mobility, mild cognitive decline. '
      'Needs companionship, medication reminders and fall-risk checks.',
);
final _ptMehwish = _patient(
  id: 'pt_205',
  ownerUserId: 'usr_cu_205',
  name: 'Mehwish Anwar',
  relationship: 'SELF',
  dateOfBirth: '1987-03-08',
  gender: 'FEMALE',
  medicalContext:
      'Iron-deficiency anaemia. Weekly IV iron infusion, observation for '
      '30 minutes afterwards.',
);
final _ptIbrahim = _patient(
  id: 'pt_206',
  ownerUserId: 'usr_cu_206',
  name: 'Ibrahim Alam',
  relationship: 'FAMILY_MEMBER',
  dateOfBirth: '1979-12-02',
  gender: 'MALE',
  medicalContext:
      'Post road-traffic accident: right tibia ORIF six weeks ago. Suture '
      'care done; now on strengthening exercises.',
);
final _ptBushra = _patient(
  id: 'pt_207',
  ownerUserId: 'usr_cu_207',
  name: 'Bushra Raza',
  relationship: 'FAMILY_MEMBER',
  dateOfBirth: '1944-07-17',
  gender: 'FEMALE',
  medicalContext:
      'Congestive heart failure (NYHA II), on furosemide. Daily weight and '
      'oedema check, oxygen saturation monitoring.',
);
final _ptSalma = _patient(
  id: 'pt_208',
  ownerUserId: 'usr_cu_208',
  name: 'Salma Shah',
  relationship: 'FAMILY_MEMBER',
  dateOfBirth: '1951-01-23',
  gender: 'FEMALE',
  medicalContext:
      'Parkinson\'s disease, stage 2. Levodopa four times daily; needs gait '
      'support and swallowing precautions at meals.',
);
final _ptRabia = _patient(
  id: 'pt_209',
  ownerUserId: 'usr_cu_209',
  name: 'Rabia Zaman',
  relationship: 'SELF',
  dateOfBirth: '1995-05-09',
  gender: 'FEMALE',
  medicalContext:
      'Second trimester of pregnancy, gestational diabetes screening due. '
      'Needs a home blood draw and BP check.',
);

final _adDha = _address(
  id: 'ad_201',
  userId: 'usr_cu_201',
  label: 'Home',
  line: 'House 142, Street 11, DHA Phase 5, Lahore',
  city: 'Lahore',
  lat: '31.47320',
  lng: '74.40830',
);
final _adGulberg = _address(
  id: 'ad_202',
  userId: 'usr_cu_202',
  label: 'Home',
  line: 'Flat 4-B, Mini Market, Gulberg III, Lahore',
  city: 'Lahore',
  lat: '31.51680',
  lng: '74.34290',
);
final _adJohar = _address(
  id: 'ad_203',
  userId: 'usr_cu_203',
  label: 'Abba\'s house',
  line: 'House 76, Block G, Johar Town, Lahore',
  city: 'Lahore',
  lat: '31.46150',
  lng: '74.26980',
);
final _adModel = _address(
  id: 'ad_204',
  userId: 'usr_cu_204',
  label: 'Home',
  line: 'House 9, Block C, Model Town, Lahore',
  city: 'Lahore',
  lat: '31.48440',
  lng: '74.32270',
);
final _adAskari = _address(
  id: 'ad_205',
  userId: 'usr_cu_205',
  label: 'Home',
  line: 'House 311, Askari XI, Lahore Cantt',
  city: 'Lahore',
  lat: '31.49900',
  lng: '74.39400',
);
final _adBahria = _address(
  id: 'ad_206',
  userId: 'usr_cu_206',
  label: 'Home',
  line: 'House 55, Sector C, Bahria Town, Lahore',
  city: 'Lahore',
  lat: '31.36810',
  lng: '74.18130',
);
final _adWapda = _address(
  id: 'ad_207',
  userId: 'usr_cu_207',
  label: 'Home',
  line: 'House 220-A, WAPDA Town, Lahore',
  city: 'Lahore',
  lat: '31.43110',
  lng: '74.25720',
);
final _adValencia = _address(
  id: 'ad_208',
  userId: 'usr_cu_208',
  label: 'Home',
  line: 'House 18, Block B, Valencia Town, Lahore',
  city: 'Lahore',
  lat: '31.40080',
  lng: '74.22160',
);
final _adCavalry = _address(
  id: 'ad_209',
  userId: 'usr_cu_209',
  label: 'Home',
  line: 'House 6, Cavalry Ground, Lahore Cantt',
  city: 'Lahore',
  lat: '31.50070',
  lng: '74.37420',
);

// ---- the caregiver's bookings ---------------------------------------------

final _bk501 = _booking(
  id: 'bk_501',
  customerId: 'usr_cu_201',
  patientId: 'pt_201',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_201',
  status: 'CONFIRMED',
  serviceType: 'NURSING',
  rate: 180000,
  type: 'RECURRING',
  weekdays: [1, 3, 5],
  startDate: _day(-30),
  endDate: _day(30),
  start: '09:00',
  end: '10:00',
  createdAt: _daysAgo(31),
  updatedAt: _daysAgo(30),
);
final _bk502 = _booking(
  id: 'bk_502',
  customerId: 'usr_cu_202',
  patientId: 'pt_202',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_202',
  status: 'CONFIRMED',
  serviceType: 'POST_SURGERY_CARE',
  rate: 220000,
  startDate: _day(0),
  endDate: _day(0),
  start: _hm(const Duration(hours: -1)),
  end: _hm(Duration.zero),
  createdAt: _daysAgo(2),
  updatedAt: _daysAgo(2),
);
final _bk503 = _booking(
  id: 'bk_503',
  customerId: 'usr_cu_203',
  patientId: 'pt_203',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_203',
  status: 'CONFIRMED',
  serviceType: 'NURSING',
  rate: 180000,
  type: 'RECURRING',
  weekdays: [2, 4, 6],
  startDate: _day(-10),
  endDate: _day(20),
  start: _hm(const Duration(minutes: -30)),
  end: _hm(const Duration(minutes: 30)),
  discountAmount: 18000,
  promoCodeId: 'promo_care10',
  createdAt: _daysAgo(11),
  updatedAt: _daysAgo(10),
);
final _bk504 = _booking(
  id: 'bk_504',
  customerId: 'usr_cu_204',
  patientId: 'pt_204',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_204',
  status: 'CONFIRMED',
  serviceType: 'ELDERLY_CARE',
  rate: 150000,
  startDate: _day(0),
  endDate: _day(0),
  start: _hm(const Duration(minutes: 45)),
  end: _hm(const Duration(minutes: 105)),
  createdAt: _daysAgo(4),
  updatedAt: _daysAgo(4),
);
final _bk505 = _booking(
  id: 'bk_505',
  customerId: 'usr_cu_205',
  patientId: 'pt_205',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_205',
  status: 'CONFIRMED',
  serviceType: 'NURSING',
  rate: 180000,
  startDate: _day(0),
  endDate: _day(0),
  start: _hm(const Duration(hours: 4)),
  end: _hm(const Duration(hours: 5)),
  createdAt: _daysAgo(1),
  updatedAt: _daysAgo(1),
);
final _bk506 = _booking(
  id: 'bk_506',
  customerId: 'usr_cu_206',
  patientId: 'pt_206',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_206',
  status: 'COMPLETED',
  serviceType: 'POST_SURGERY_CARE',
  rate: 220000,
  startDate: _day(-8),
  endDate: _day(-8),
  start: '16:00',
  end: '17:00',
  createdAt: _daysAgo(10),
  updatedAt: _daysAgo(8),
);
final _bk507 = _booking(
  id: 'bk_507',
  customerId: 'usr_cu_203',
  patientId: 'pt_203',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_203',
  status: 'CANCELLED',
  serviceType: 'NURSING',
  rate: 180000,
  startDate: _day(-5),
  endDate: _day(-5),
  start: '11:00',
  end: '12:00',
  cancelledAt: _daysAgo(6),
  cancelledById: 'usr_cu_203',
  cancelReason: 'Patient was admitted to hospital for a day procedure.',
  createdAt: _daysAgo(9),
  updatedAt: _daysAgo(6),
);
final _bk508 = _booking(
  id: 'bk_508',
  customerId: 'usr_cu_202',
  patientId: 'pt_202',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_202',
  status: 'COMPLETED',
  serviceType: 'NURSING',
  rate: 180000,
  startDate: _day(-20),
  endDate: _day(-20),
  start: '10:00',
  end: '11:00',
  createdAt: _daysAgo(22),
  updatedAt: _daysAgo(20),
);
final _bk509 = _booking(
  id: 'bk_509',
  customerId: 'usr_cu_204',
  patientId: 'pt_204',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_204',
  status: 'COMPLETED',
  serviceType: 'ELDERLY_CARE',
  rate: 150000,
  startDate: _day(-46),
  endDate: _day(-46),
  start: '15:00',
  end: '16:00',
  createdAt: _daysAgo(48),
  updatedAt: _daysAgo(46),
);
final _bk510 = _booking(
  id: 'bk_510',
  customerId: 'usr_cu_206',
  patientId: 'pt_206',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_206',
  status: 'DECLINED',
  serviceType: 'NURSING',
  rate: 180000,
  startDate: _day(-12),
  endDate: _day(-12),
  start: '08:00',
  end: '09:00',
  createdAt: _daysAgo(13),
  updatedAt: _daysAgo(13),
);

// Pending requests — note the three different respond-by deadlines (the first
// is inside two hours, so the card renders as urgent).
final _bk601 = _booking(
  id: 'bk_601',
  customerId: 'usr_cu_207',
  patientId: 'pt_207',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_207',
  status: 'REQUESTED',
  serviceType: 'NURSING',
  rate: 180000,
  startDate: _day(1),
  endDate: _day(1),
  start: '08:00',
  end: '09:00',
  respondBy: _inMinutes(75),
  discountAmount: 20000,
  promoCodeId: 'promo_first20',
  createdAt: _minutesAgo(45),
  updatedAt: _minutesAgo(45),
);
final _bk602 = _booking(
  id: 'bk_602',
  customerId: 'usr_cu_208',
  patientId: 'pt_208',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_208',
  status: 'REQUESTED',
  serviceType: 'NURSING',
  rate: 180000,
  type: 'RECURRING',
  weekdays: [2, 4],
  startDate: _day(2),
  endDate: _day(30),
  start: '16:00',
  end: '17:00',
  respondBy: _inHours(5),
  createdAt: _minutesAgo(140),
  updatedAt: _minutesAgo(140),
);
final _bk603 = _booking(
  id: 'bk_603',
  customerId: 'usr_cu_209',
  patientId: 'pt_209',
  caregiverId: _selfCaregiverId,
  addressId: 'ad_209',
  status: 'REQUESTED',
  serviceType: 'NURSING',
  rate: 180000,
  startDate: _day(3),
  endDate: _day(3),
  start: '10:30',
  end: '11:30',
  respondBy: _inHours(22),
  createdAt: _minutesAgo(320),
  updatedAt: _minutesAgo(320),
);

/// Every visit on the caregiver's calendar — today in mixed states, a few
/// upcoming, and a history that spans two months for the reports screen.
final List<_Appointment> _cgAppointments = [
  // --- today ---------------------------------------------------------------
  _Appointment(
    visit: _visit(
      id: 'vs_901',
      bookingId: 'bk_501',
      date: _day(0),
      start: _hm(const Duration(hours: -3)),
      end: _hm(const Duration(hours: -2)),
      status: 'COMPLETED',
      enRouteAt: _minutesAgo(205),
      checkInAt: _minutesAgo(180),
      checkOutAt: _minutesAgo(120),
      lat: '31.47320',
      lng: '74.40830',
      createdAt: _daysAgo(30),
      updatedAt: _minutesAgo(118),
    ),
    booking: _bk501,
    patient: _ptNasreen,
    address: _adDha,
    customer: _cuImran,
    caregiverUserId: _selfUserId,
    note: _note(
      visitId: 'vs_901',
      caregiverId: _selfCaregiverId,
      summary:
          'BP 138/86, pulse 78. Assisted with morning mobility and completed '
          'the physiotherapist\'s shoulder set. Appetite improving; family '
          'reminded about evening amlodipine.',
      submittedAt: _minutesAgo(116),
    ),
    payments: [
      _visitPayment(
        id: 'pay_901',
        method: 'CASH',
        status: 'PENDING',
        amount: 180000,
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_902',
      bookingId: 'bk_502',
      date: _day(0),
      start: _hm(const Duration(hours: -1)),
      end: _hm(Duration.zero),
      status: 'CHECKED_IN',
      enRouteAt: _minutesAgo(80),
      checkInAt: _minutesAgo(55),
      lat: '31.51680',
      lng: '74.34290',
      createdAt: _daysAgo(2),
      updatedAt: _minutesAgo(55),
    ),
    booking: _bk502,
    patient: _ptHira,
    address: _adGulberg,
    customer: _cuHira,
    caregiverUserId: _selfUserId,
    prescriptions: [
      _prescription(
        id: 'px_01',
        bookingId: 'bk_502',
        uploadedById: 'usr_cu_202',
        createdAt: _daysAgo(2),
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_903',
      bookingId: 'bk_503',
      date: _day(0),
      start: _hm(const Duration(minutes: -30)),
      end: _hm(const Duration(minutes: 30)),
      status: 'IN_PROGRESS',
      enRouteAt: _minutesAgo(50),
      checkInAt: _minutesAgo(28),
      lat: '31.46150',
      lng: '74.26980',
      createdAt: _daysAgo(10),
      updatedAt: _minutesAgo(26),
    ),
    booking: _bk503,
    patient: _ptRauf,
    address: _adJohar,
    customer: _cuTariq,
    caregiverUserId: _selfUserId,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_904',
      bookingId: 'bk_504',
      date: _day(0),
      start: _hm(const Duration(minutes: 45)),
      end: _hm(const Duration(minutes: 105)),
      status: 'EN_ROUTE',
      enRouteAt: _minutesAgo(6),
      lat: '31.48440',
      lng: '74.32270',
      createdAt: _daysAgo(4),
      updatedAt: _minutesAgo(6),
    ),
    booking: _bk504,
    patient: _ptRehana,
    address: _adModel,
    customer: _cuFatima,
    caregiverUserId: _selfUserId,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_905',
      bookingId: 'bk_505',
      date: _day(0),
      start: _hm(const Duration(hours: 4)),
      end: _hm(const Duration(hours: 5)),
      status: 'CONFIRMED',
      lat: '31.49900',
      lng: '74.39400',
      createdAt: _daysAgo(1),
      updatedAt: _daysAgo(1),
    ),
    booking: _bk505,
    patient: _ptMehwish,
    address: _adAskari,
    customer: _cuMehwish,
    caregiverUserId: _selfUserId,
  ),
  // --- upcoming ------------------------------------------------------------
  _Appointment(
    visit: _visit(
      id: 'vs_906',
      bookingId: 'bk_501',
      date: _day(1),
      start: '09:00',
      end: '10:00',
      status: 'CONFIRMED',
      createdAt: _daysAgo(30),
      updatedAt: _daysAgo(30),
    ),
    booking: _bk501,
    patient: _ptNasreen,
    address: _adDha,
    customer: _cuImran,
    caregiverUserId: _selfUserId,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_907',
      bookingId: 'bk_503',
      date: _day(1),
      start: '12:30',
      end: '13:30',
      status: 'CONFIRMED',
      lat: '31.46150',
      lng: '74.26980',
      createdAt: _daysAgo(10),
      updatedAt: _daysAgo(10),
    ),
    booking: _bk503,
    patient: _ptRauf,
    address: _adJohar,
    customer: _cuTariq,
    caregiverUserId: _selfUserId,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_908',
      bookingId: 'bk_501',
      date: _day(3),
      start: '09:00',
      end: '10:00',
      status: 'CONFIRMED',
      createdAt: _daysAgo(30),
      updatedAt: _daysAgo(30),
    ),
    booking: _bk501,
    patient: _ptNasreen,
    address: _adDha,
    customer: _cuImran,
    caregiverUserId: _selfUserId,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_909',
      bookingId: 'bk_503',
      date: _day(4),
      start: '12:30',
      end: '13:30',
      status: 'CONFIRMED',
      lat: '31.46150',
      lng: '74.26980',
      createdAt: _daysAgo(10),
      updatedAt: _daysAgo(10),
    ),
    booking: _bk503,
    patient: _ptRauf,
    address: _adJohar,
    customer: _cuTariq,
    caregiverUserId: _selfUserId,
  ),
  // --- history -------------------------------------------------------------
  _Appointment(
    visit: _visit(
      id: 'vs_910',
      bookingId: 'bk_501',
      date: _day(-2),
      start: '09:00',
      end: '10:00',
      status: 'COMPLETED',
      enRouteAt: _daysAgo(2),
      checkInAt: _daysAgo(2),
      checkOutAt: _daysAgo(2),
      createdAt: _daysAgo(30),
      updatedAt: _daysAgo(2),
    ),
    booking: _bk501,
    patient: _ptNasreen,
    address: _adDha,
    customer: _cuImran,
    caregiverUserId: _selfUserId,
    note: _note(
      visitId: 'vs_910',
      caregiverId: _selfCaregiverId,
      summary:
          'BP 142/88. Transfers from bed to chair with one-person assist. '
          'Skin intact, no oedema. Advised family to raise fluid intake.',
      submittedAt: _daysAgo(2),
    ),
    payments: [
      _visitPayment(
        id: 'pay_910',
        method: 'CASH',
        status: 'PAID',
        amount: 180000,
        paidAt: _daysAgo(2),
        customerConfirmedAt: _daysAgo(2),
        caregiverConfirmedAt: _daysAgo(2),
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_911',
      bookingId: 'bk_506',
      date: _day(-8),
      start: '16:00',
      end: '17:00',
      status: 'COMPLETED',
      enRouteAt: _daysAgo(8),
      checkInAt: _daysAgo(8),
      checkOutAt: _daysAgo(8),
      lat: '31.36810',
      lng: '74.18130',
      createdAt: _daysAgo(10),
      updatedAt: _daysAgo(8),
    ),
    booking: _bk506,
    patient: _ptIbrahim,
    address: _adBahria,
    customer: _cuShahzad,
    caregiverUserId: _selfUserId,
    note: _note(
      visitId: 'vs_911',
      caregiverId: _selfCaregiverId,
      summary:
          'Sutures removed, wound edges well apposed with no discharge. '
          'Taught quadriceps sets and ankle pumps; cleared for partial '
          'weight bearing per the surgeon\'s note.',
      submittedAt: _daysAgo(8),
    ),
    review: _review(
      visitId: 'vs_911',
      customerId: 'usr_cu_206',
      caregiverId: _selfCaregiverId,
      rating: 5,
      comment:
          'Sana baji explained every step to my brother and was very gentle '
          'with the dressing. Highly recommended.',
      createdAt: _daysAgo(7),
    ),
    payments: [
      _visitPayment(
        id: 'pay_911',
        method: 'CARD',
        status: 'PAID',
        amount: 220000,
        paidAt: _daysAgo(8),
        customerConfirmedAt: _daysAgo(8),
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_912',
      bookingId: 'bk_507',
      date: _day(-5),
      start: '11:00',
      end: '12:00',
      status: 'CANCELLED',
      lat: '31.46150',
      lng: '74.26980',
      createdAt: _daysAgo(9),
      updatedAt: _daysAgo(6),
    ),
    booking: _bk507,
    patient: _ptRauf,
    address: _adJohar,
    customer: _cuTariq,
    caregiverUserId: _selfUserId,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_913',
      bookingId: 'bk_508',
      date: _day(-20),
      start: '10:00',
      end: '11:00',
      status: 'COMPLETED',
      enRouteAt: _daysAgo(20),
      checkInAt: _daysAgo(20),
      checkOutAt: _daysAgo(20),
      lat: '31.51680',
      lng: '74.34290',
      createdAt: _daysAgo(22),
      updatedAt: _daysAgo(20),
    ),
    booking: _bk508,
    patient: _ptHira,
    address: _adGulberg,
    customer: _cuHira,
    caregiverUserId: _selfUserId,
    note: _note(
      visitId: 'vs_913',
      caregiverId: _selfCaregiverId,
      summary:
          'Dressing changed with sterile technique; wound clean and dry. '
          'Temperature 98.4 F. Next change in 48 hours.',
      submittedAt: _daysAgo(20),
    ),
    review: _review(
      visitId: 'vs_913',
      customerId: 'usr_cu_202',
      caregiverId: _selfCaregiverId,
      rating: 4,
      comment: 'On time and very professional. Dressing was done quickly.',
      createdAt: _daysAgo(19),
    ),
    payments: [
      _visitPayment(
        id: 'pay_913',
        method: 'JAZZCASH',
        status: 'PAID',
        amount: 180000,
        paidAt: _daysAgo(20),
        customerConfirmedAt: _daysAgo(20),
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_914',
      bookingId: 'bk_509',
      date: _day(-46),
      start: '15:00',
      end: '16:00',
      status: 'COMPLETED',
      enRouteAt: _daysAgo(46),
      checkInAt: _daysAgo(46),
      checkOutAt: _daysAgo(46),
      lat: '31.48440',
      lng: '74.32270',
      createdAt: _daysAgo(48),
      updatedAt: _daysAgo(46),
    ),
    booking: _bk509,
    patient: _ptRehana,
    address: _adModel,
    customer: _cuFatima,
    caregiverUserId: _selfUserId,
    note: _note(
      visitId: 'vs_914',
      caregiverId: _selfCaregiverId,
      summary:
          'Companionship visit. Walked to the lawn with a walker, no '
          'unsteadiness. Pill organiser refilled for the week.',
      submittedAt: _daysAgo(46),
    ),
    payments: [
      _visitPayment(
        id: 'pay_914',
        method: 'CASH',
        status: 'PAID',
        amount: 150000,
        paidAt: _daysAgo(46),
        customerConfirmedAt: _daysAgo(46),
        caregiverConfirmedAt: _daysAgo(46),
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_915',
      bookingId: 'bk_510',
      date: _day(-12),
      start: '08:00',
      end: '09:00',
      status: 'DECLINED',
      lat: '31.36810',
      lng: '74.18130',
      createdAt: _daysAgo(13),
      updatedAt: _daysAgo(13),
    ),
    booking: _bk510,
    patient: _ptIbrahim,
    address: _adBahria,
    customer: _cuShahzad,
    caregiverUserId: _selfUserId,
  ),
];

/// The REQUESTED bookings, with the visits they would create on accept.
final List<_Appointment> _cgRequests = [
  _Appointment(
    visit: _visit(
      id: 'vs_920',
      bookingId: 'bk_601',
      date: _day(1),
      start: '08:00',
      end: '09:00',
      status: 'REQUESTED',
      lat: '31.43110',
      lng: '74.25720',
      createdAt: _minutesAgo(45),
      updatedAt: _minutesAgo(45),
    ),
    booking: _bk601,
    patient: _ptBushra,
    address: _adWapda,
    customer: _cuKashif,
    caregiverUserId: _selfUserId,
    prescriptions: [
      _prescription(
        id: 'px_02',
        bookingId: 'bk_601',
        uploadedById: 'usr_cu_207',
        mimeType: 'image/jpeg',
        sizeBytes: 742310,
        createdAt: _minutesAgo(44),
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_921',
      bookingId: 'bk_602',
      date: _day(2),
      start: '16:00',
      end: '17:00',
      status: 'REQUESTED',
      lat: '31.40080',
      lng: '74.22160',
      createdAt: _minutesAgo(140),
      updatedAt: _minutesAgo(140),
    ),
    booking: _bk602,
    patient: _ptSalma,
    address: _adValencia,
    customer: _cuOwais,
    caregiverUserId: _selfUserId,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_922',
      bookingId: 'bk_602',
      date: _day(4),
      start: '16:00',
      end: '17:00',
      status: 'REQUESTED',
      lat: '31.40080',
      lng: '74.22160',
      createdAt: _minutesAgo(140),
      updatedAt: _minutesAgo(140),
    ),
    booking: _bk602,
    patient: _ptSalma,
    address: _adValencia,
    customer: _cuOwais,
    caregiverUserId: _selfUserId,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_923',
      bookingId: 'bk_603',
      date: _day(3),
      start: '10:30',
      end: '11:30',
      status: 'REQUESTED',
      lat: '31.50070',
      lng: '74.37420',
      createdAt: _minutesAgo(320),
      updatedAt: _minutesAgo(320),
    ),
    booking: _bk603,
    patient: _ptRabia,
    address: _adCavalry,
    customer: _cuRabia,
    caregiverUserId: _selfUserId,
  ),
];

/// `GET /caregiver/visits` — honours `date`, `from`/`to`, `status`, `sort`.
List<Map<String, dynamic>> _cgVisitsFiltered(Map<String, dynamic> q) {
  final date = _qStr(q, 'date');
  final from = _qStr(q, 'from');
  final to = _qStr(q, 'to');
  final status = _qStr(q, 'status');

  final rows = <_Appointment>[
    for (final a in _cgAppointments)
      if ((date == null || a.date == date) &&
          (from == null || a.date.compareTo(from) >= 0) &&
          (to == null || a.date.compareTo(to) <= 0) &&
          (status == null || a.status == status))
        a,
  ];

  final desc = _qStr(q, 'sort') == 'desc';
  rows.sort((a, b) {
    final k1 = '${a.date} ${a.visit['timeWindowStart']}';
    final k2 = '${b.date} ${b.visit['timeWindowStart']}';
    return desc ? k2.compareTo(k1) : k1.compareTo(k2);
  });
  return [for (final a in rows) a.listItem];
}

/// `GET /caregiver/bookings` — honours `status`.
List<Map<String, dynamic>> _cgBookingsFiltered(Map<String, dynamic> q) {
  final rows = _bookingRows([..._cgRequests, ..._cgAppointments]);
  return _filterByStatus(rows, q);
}

// ---- caregiver money ------------------------------------------------------

final List<Map<String, dynamic>> _cgPayoutAccounts = [
  {
    'id': 'pa_01',
    'caregiverId': _selfCaregiverId,
    'type': 'BANK',
    'provider': 'HBL',
    'accountTitle': 'Sana Tariq',
    'accountNumber': '******4321',
    'createdAt': _daysAgo(280),
    'updatedAt': _daysAgo(280),
  },
  {
    'id': 'pa_02',
    'caregiverId': _selfCaregiverId,
    'type': 'MOBILE_WALLET',
    'provider': 'JazzCash',
    'accountTitle': 'Sana Tariq',
    'accountNumber': '******7788',
    'createdAt': _daysAgo(96),
    'updatedAt': _daysAgo(96),
  },
];

Map<String, dynamic> _payout({
  required String id,
  required String accountId,
  required int amount,
  required String status,
  required String requestedAt,
  String? processedAt,
  String? transferredAt,
  String? caregiverConfirmedAt,
  String? transferReference,
  String? rejectionReason,
  String? note,
}) =>
    {
      'id': id,
      'caregiverId': _selfCaregiverId,
      'payoutAccountId': accountId,
      'amount': amount,
      'status': status,
      'requestedAt': requestedAt,
      'processedAt': processedAt,
      'transferredAt': transferredAt,
      'caregiverConfirmedAt': caregiverConfirmedAt,
      'issueReportedAt': null,
      'issueNote': null,
      'transferReference': transferReference,
      'rejectionReason': rejectionReason,
      'note': note,
    };

final List<Map<String, dynamic>> _cgPayoutRows = [
  _payout(
    id: 'po_04',
    accountId: 'pa_01',
    amount: 765000,
    status: 'REQUESTED',
    requestedAt: _daysAgo(1),
  ),
  _payout(
    id: 'po_03',
    accountId: 'pa_01',
    amount: 918000,
    status: 'TRANSFERRED',
    requestedAt: _daysAgo(4),
    processedAt: _daysAgo(3),
    transferredAt: _daysAgo(2),
    transferReference: 'HBL-TRF-990143',
    note: 'Transferred to HBL ****4321. Please confirm once credited.',
  ),
  _payout(
    id: 'po_02',
    accountId: 'pa_02',
    amount: 306000,
    status: 'REJECTED',
    requestedAt: _daysAgo(12),
    processedAt: _daysAgo(11),
    rejectionReason: 'Wallet account title did not match the CNIC on file.',
  ),
  _payout(
    id: 'po_01',
    accountId: 'pa_01',
    amount: 1224000,
    status: 'PAID',
    requestedAt: _daysAgo(26),
    processedAt: _daysAgo(25),
    transferredAt: _daysAgo(24),
    caregiverConfirmedAt: _daysAgo(23),
    transferReference: 'HBL-TRF-558210',
  ),
];

/// `GET /caregiver/payouts` items — the request row plus its account.
final List<Map<String, dynamic>> _cgPayouts = [
  for (final r in _cgPayoutRows)
    {
      ...r,
      'payoutAccount': _cgPayoutAccounts
          .firstWhere((a) => a['id'] == r['payoutAccountId']),
    },
];

final Map<String, dynamic> _cgEarnings = {
  'availableAmount': 1530000,
  'availableCount': 10,
  'pendingAmount': 612000,
  'pendingCount': 4,
  'lifetimeEarnings': 27540000,
  'lifetimeCommission': 4860000,
  'lifetimeVisits': 184,
  'recentPayoutRequests': _cgPayoutRows,
};

// ===========================================================================
// CUSTOMER FIXTURES
// ===========================================================================

final List<Map<String, dynamic>> _cuPatients = [
  _patient(
    id: 'pt_c1',
    ownerUserId: _selfUserId,
    name: 'Sana Tariq',
    relationship: 'SELF',
    dateOfBirth: '1991-04-12',
    gender: 'FEMALE',
    medicalContext:
        'Mild asthma, uses a salbutamol inhaler as needed. No known drug '
        'allergies.',
  ),
  _patient(
    id: 'pt_c2',
    ownerUserId: _selfUserId,
    name: 'Abdul Ghafoor Tariq',
    relationship: 'FAMILY_MEMBER',
    dateOfBirth: '1949-08-02',
    gender: 'MALE',
    medicalContext:
        'Type 2 diabetes (12 yrs) and hypertension. Post-stroke left-side '
        'weakness since Feb 2026. On metformin 1 g twice daily and '
        'amlodipine 5 mg. Needs BP checks, sugar log and assisted mobility.',
  ),
  _patient(
    id: 'pt_c3',
    ownerUserId: _selfUserId,
    name: 'Rukhsana Tariq',
    relationship: 'FAMILY_MEMBER',
    dateOfBirth: '1957-03-19',
    gender: 'FEMALE',
    medicalContext:
        'Bilateral knee osteoarthritis; right total knee replacement in '
        'Aug 2026. Physiotherapy twice weekly, paracetamol as needed.',
  ),
];

final List<Map<String, dynamic>> _cuAddresses = [
  _address(
    id: 'ad_c1',
    userId: _selfUserId,
    label: 'Home',
    line: 'House 24, Street 8, DHA Phase 5, Lahore',
    city: 'Lahore',
    lat: '31.47320',
    lng: '74.40830',
  ),
  _address(
    id: 'ad_c2',
    userId: _selfUserId,
    label: 'Parents\' house',
    line: '12-B, Main Boulevard, Gulberg III, Lahore',
    city: 'Lahore',
    lat: '31.51680',
    lng: '74.34290',
  ),
  _address(
    id: 'ad_c3',
    userId: _selfUserId,
    label: 'Karachi flat',
    line: 'Apartment 702, Block 5, Clifton, Karachi',
    city: 'Karachi',
    lat: '24.81070',
    lng: '67.03110',
  ),
];

final List<Map<String, dynamic>> _cuEmergencyContacts = [
  {
    'id': 'ec_01',
    'userId': _selfUserId,
    'name': 'Bilal Tariq (brother)',
    'phone': '+923004455667',
    'createdAt': _daysAgo(180),
    'updatedAt': _daysAgo(180),
  },
  {
    'id': 'ec_02',
    'userId': _selfUserId,
    'name': 'Dr. Mona Shafiq (family physician)',
    'phone': '+923211234567',
    'createdAt': _daysAgo(150),
    'updatedAt': _daysAgo(150),
  },
];

// ---- directory ------------------------------------------------------------

Map<String, dynamic> _dirCaregiver({
  required String id,
  required String fullName,
  required String specialty,
  required int rate,
  required int experienceYears,
  required String rating,
  required int ratingCount,
  required List<String> cities,
  required String badge,
  required String bio,
}) =>
    {
      'id': id,
      'specialty': specialty,
      'ratePerVisit': rate,
      'experienceYears': experienceYears,
      'bio': bio,
      'ratingAverage': rating,
      'ratingCount': ratingCount,
      'serviceArea': {'cities': cities},
      'user': {'fullName': fullName},
      // Left null on purpose: fixtures must render with no network access, so
      // the UI falls back to its initials avatar.
      'photoUrl': null,
      'badge': badge,
    };

final List<Map<String, dynamic>> _directory = [
  _dirCaregiver(
    id: 'cg_1001',
    fullName: 'Ayesha Siddiqui',
    specialty: 'NURSING',
    rate: 180000,
    experienceYears: 7,
    rating: '4.9',
    ratingCount: 126,
    cities: ['Lahore'],
    badge: 'GOLD',
    bio: 'Registered nurse (PNC). Wound care, IV therapy and post-stroke '
        'home nursing. Works across DHA, Cantt and Gulberg.',
  ),
  _dirCaregiver(
    id: 'cg_1002',
    fullName: 'Dr. Hassan Raza',
    specialty: 'DOCTOR',
    rate: 350000,
    experienceYears: 12,
    rating: '4.8',
    ratingCount: 88,
    cities: ['Lahore', 'Karachi'],
    badge: 'PLATINUM',
    bio: 'MBBS, FCPS (Medicine). Home consultations for diabetes, '
        'hypertension and geriatric care. Writes digital prescriptions.',
  ),
  _dirCaregiver(
    id: 'cg_1003',
    fullName: 'Bilal Ahmed',
    specialty: 'PHYSIOTHERAPY',
    rate: 220000,
    experienceYears: 5,
    rating: '4.6',
    ratingCount: 54,
    cities: ['Lahore'],
    badge: 'SILVER',
    bio: 'DPT. Post-operative knee and hip rehabilitation, stroke gait '
        'retraining, manual therapy for back pain.',
  ),
  _dirCaregiver(
    id: 'cg_1004',
    fullName: 'Nadia Kamal',
    specialty: 'ELDERLY_CARE',
    rate: 150000,
    experienceYears: 9,
    rating: '4.7',
    ratingCount: 73,
    cities: ['Karachi'],
    badge: 'GOLD',
    bio: 'Attendant for elderly companionship, medication reminders, '
        'bathing assistance and fall-risk checks.',
  ),
  _dirCaregiver(
    id: 'cg_1005',
    fullName: 'Usman Javed',
    specialty: 'POST_SURGERY_CARE',
    rate: 260000,
    experienceYears: 4,
    rating: '4.5',
    ratingCount: 31,
    cities: ['Lahore'],
    badge: 'BRONZE',
    bio: 'Charge nurse with surgical-ward experience. Drain care, suture '
        'removal and mobilisation after orthopaedic surgery.',
  ),
  _dirCaregiver(
    id: 'cg_1006',
    fullName: 'Mariam Zafar',
    specialty: 'NURSING',
    rate: 165000,
    experienceYears: 11,
    rating: '4.9',
    ratingCount: 212,
    cities: ['Karachi'],
    badge: 'PLATINUM',
    bio: 'Senior nurse. Paediatric and adult home nursing, nebulisation, '
        'catheter and NG-tube care. Available for night shifts.',
  ),
  _dirCaregiver(
    id: 'cg_1007',
    fullName: 'Dr. Sadia Iqbal',
    specialty: 'DOCTOR',
    rate: 400000,
    experienceYears: 15,
    rating: '4.7',
    ratingCount: 45,
    cities: ['Karachi'],
    badge: 'GOLD',
    bio: 'MBBS, MCPS (Family Medicine). Chronic-disease reviews, home lab '
        'ordering and medication reconciliation for older adults.',
  ),
];

List<Map<String, dynamic>> _directoryFiltered(Map<String, dynamic> q) {
  final specialty = _qStr(q, 'specialty');
  final city = _qStr(q, 'city');
  return [
    for (final c in _directory)
      if ((specialty == null || c['specialty'] == specialty) &&
          (city == null ||
              ((c['serviceArea'] as Map)['cities'] as List).contains(city)))
        c,
  ];
}

Map<String, dynamic>? _publicCaregiver(String id) {
  final base = _pick(_directory, id);
  if (base == null) return null;
  final isDoctor = base['specialty'] == 'DOCTOR';
  return {
    ...base,
    'licenseNumber': isDoctor ? 'PMDC-61204-P' : 'PNC-LHR-77431',
    'licenseBody': isDoctor ? 'PMDC' : 'PNC',
    'createdAt': _daysAgo(410),
    'availabilityRules': [
      for (var day = 1; day <= 5; day++)
        {'dayOfWeek': day, 'startTime': '09:00', 'endTime': '18:00'},
      {'dayOfWeek': 6, 'startTime': '10:00', 'endTime': '15:00'},
    ],
  };
}

final List<Map<String, dynamic>> _nearby = [
  {..._directory[0], 'distanceMeters': 1400, 'etaMinutes': 9, 'availableNow': true},
  {..._directory[4], 'distanceMeters': 3200, 'etaMinutes': 14, 'availableNow': true},
  {..._directory[2], 'distanceMeters': 5100, 'etaMinutes': 21, 'availableNow': true},
  {..._directory[1], 'distanceMeters': 7600, 'etaMinutes': 28, 'availableNow': false},
];

List<Map<String, dynamic>> _nearbyFiltered(Map<String, dynamic> q) {
  final specialty = _qStr(q, 'specialty');
  if (specialty == null) return _nearby;
  return [
    for (final c in _nearby)
      if (c['specialty'] == specialty) c,
  ];
}

Map<String, dynamic> _promoQuote(Map<String, dynamic> q) {
  final code = _qStr(q, 'code') ?? 'CARE10';
  return {
    'code': code.toUpperCase(),
    'discountAmount': 18000,
    'perVisitAfterDiscount': 162000,
  };
}

// ---- the customer's own bookings and visits -------------------------------

Map<String, dynamic> _caregiverRef({
  required String id,
  required String specialty,
  required String fullName,
  required double rating,
  required int ratingCount,
}) =>
    {
      'id': id,
      'specialty': specialty,
      'userId': 'usr_${id}_u',
      'user': {'fullName': fullName},
      'ratingAverage': rating,
      'ratingCount': ratingCount,
    };

final _refAyesha = _caregiverRef(
    id: 'cg_1001',
    specialty: 'NURSING',
    fullName: 'Ayesha Siddiqui',
    rating: 4.9,
    ratingCount: 126);
final _refHassan = _caregiverRef(
    id: 'cg_1002',
    specialty: 'DOCTOR',
    fullName: 'Dr. Hassan Raza',
    rating: 4.8,
    ratingCount: 88);
final _refBilal = _caregiverRef(
    id: 'cg_1003',
    specialty: 'PHYSIOTHERAPY',
    fullName: 'Bilal Ahmed',
    rating: 4.6,
    ratingCount: 54);
final _refUsman = _caregiverRef(
    id: 'cg_1005',
    specialty: 'POST_SURGERY_CARE',
    fullName: 'Usman Javed',
    rating: 4.5,
    ratingCount: 31);
final _refMariam = _caregiverRef(
    id: 'cg_1006',
    specialty: 'NURSING',
    fullName: 'Mariam Zafar',
    rating: 4.9,
    ratingCount: 212);

final _self = _person(
    id: _selfUserId, fullName: 'Sana Tariq', phone: '+923001234567');

final _cb701 = _booking(
  id: 'cb_701',
  customerId: _selfUserId,
  patientId: 'pt_c2',
  caregiverId: 'cg_1001',
  addressId: 'ad_c2',
  status: 'CONFIRMED',
  serviceType: 'NURSING',
  rate: 180000,
  type: 'RECURRING',
  weekdays: [1, 3, 5],
  startDate: _day(-14),
  endDate: _day(16),
  start: _hm(const Duration(minutes: 45)),
  end: _hm(const Duration(minutes: 105)),
  createdAt: _daysAgo(15),
  updatedAt: _daysAgo(14),
);
final _cb702 = _booking(
  id: 'cb_702',
  customerId: _selfUserId,
  patientId: 'pt_c2',
  caregiverId: 'cg_1002',
  addressId: 'ad_c2',
  status: 'REQUESTED',
  serviceType: 'DOCTOR',
  rate: 350000,
  startDate: _day(1),
  endDate: _day(1),
  start: '17:00',
  end: '18:00',
  respondBy: _inHours(2),
  createdAt: _minutesAgo(35),
  updatedAt: _minutesAgo(35),
);
final _cb703 = _booking(
  id: 'cb_703',
  customerId: _selfUserId,
  patientId: 'pt_c3',
  caregiverId: 'cg_1003',
  addressId: 'ad_c1',
  status: 'COMPLETED',
  serviceType: 'PHYSIOTHERAPY',
  rate: 220000,
  type: 'RECURRING',
  weekdays: [2, 5],
  startDate: _day(-40),
  endDate: _day(-10),
  start: '11:00',
  end: '12:00',
  createdAt: _daysAgo(42),
  updatedAt: _daysAgo(10),
);
final _cb704 = _booking(
  id: 'cb_704',
  customerId: _selfUserId,
  patientId: 'pt_c1',
  caregiverId: 'cg_1005',
  addressId: 'ad_c1',
  status: 'CANCELLED',
  serviceType: 'POST_SURGERY_CARE',
  rate: 260000,
  startDate: _day(-6),
  endDate: _day(-6),
  start: '14:00',
  end: '15:00',
  cancelledAt: _daysAgo(7),
  cancelledById: _selfUserId,
  cancelReason: 'Plans changed — the hospital kept her an extra night.',
  createdAt: _daysAgo(9),
  updatedAt: _daysAgo(7),
);
final _cb705 = _booking(
  id: 'cb_705',
  customerId: _selfUserId,
  patientId: 'pt_c1',
  caregiverId: 'cg_1006',
  addressId: 'ad_c3',
  status: 'DECLINED',
  serviceType: 'NURSING',
  rate: 165000,
  startDate: _day(-9),
  endDate: _day(-9),
  start: '20:00',
  end: '21:00',
  createdAt: _daysAgo(10),
  updatedAt: _daysAgo(10),
);
final _cb706 = _booking(
  id: 'cb_706',
  customerId: _selfUserId,
  patientId: 'pt_c2',
  caregiverId: 'cg_1002',
  addressId: 'ad_c2',
  status: 'COMPLETED',
  serviceType: 'DOCTOR',
  rate: 350000,
  startDate: _day(-3),
  endDate: _day(-3),
  start: '11:00',
  end: '12:00',
  createdAt: _daysAgo(5),
  updatedAt: _daysAgo(3),
);

final _ptC1 = _cuPatients[0];
final _ptC2 = _cuPatients[1];
final _ptC3 = _cuPatients[2];
final _adC1 = _cuAddresses[0];
final _adC2 = _cuAddresses[1];
final _adC3 = _cuAddresses[2];

final List<_Appointment> _cuAppointments = [
  // Live now: the caregiver is on her way.
  _Appointment(
    visit: _visit(
      id: 'vs_c01',
      bookingId: 'cb_701',
      date: _day(0),
      start: _hm(const Duration(minutes: 45)),
      end: _hm(const Duration(minutes: 105)),
      status: 'EN_ROUTE',
      enRouteAt: _minutesAgo(8),
      lat: '31.51680',
      lng: '74.34290',
      createdAt: _daysAgo(14),
      updatedAt: _minutesAgo(8),
    ),
    booking: _cb701,
    patient: _ptC2,
    address: _adC2,
    customer: _self,
    caregiverUserId: 'usr_cg_1001_u',
    caregiverRef: _refAyesha,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_c02',
      bookingId: 'cb_701',
      date: _day(2),
      start: '17:00',
      end: '18:00',
      status: 'CONFIRMED',
      lat: '31.51680',
      lng: '74.34290',
      createdAt: _daysAgo(14),
      updatedAt: _daysAgo(14),
    ),
    booking: _cb701,
    patient: _ptC2,
    address: _adC2,
    customer: _self,
    caregiverUserId: 'usr_cg_1001_u',
    caregiverRef: _refAyesha,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_c03',
      bookingId: 'cb_701',
      date: _day(-2),
      start: '17:00',
      end: '18:00',
      status: 'COMPLETED',
      enRouteAt: _daysAgo(2),
      checkInAt: _daysAgo(2),
      checkOutAt: _daysAgo(2),
      lat: '31.51680',
      lng: '74.34290',
      createdAt: _daysAgo(14),
      updatedAt: _daysAgo(2),
    ),
    booking: _cb701,
    patient: _ptC2,
    address: _adC2,
    customer: _self,
    caregiverUserId: 'usr_cg_1001_u',
    caregiverRef: _refAyesha,
    note: _note(
      visitId: 'vs_c03',
      caregiverId: 'cg_1001',
      summary:
          'BP 134/84, fasting sugar 148 mg/dL. Assisted walking to the gate '
          'and back with a cane. Left-hand grip improving. Reminded the '
          'family about the evening metformin dose.',
      submittedAt: _daysAgo(2),
    ),
    payments: [
      _visitPayment(
        id: 'pay_c01',
        method: 'CASH',
        status: 'PAID',
        amount: 180000,
        paidAt: _daysAgo(2),
        customerConfirmedAt: _daysAgo(2),
        caregiverConfirmedAt: _daysAgo(2),
      ),
    ],
  ),
  // Waiting on the doctor to accept.
  _Appointment(
    visit: _visit(
      id: 'vs_c04',
      bookingId: 'cb_702',
      date: _day(1),
      start: '17:00',
      end: '18:00',
      status: 'REQUESTED',
      lat: '31.51680',
      lng: '74.34290',
      createdAt: _minutesAgo(35),
      updatedAt: _minutesAgo(35),
    ),
    booking: _cb702,
    patient: _ptC2,
    address: _adC2,
    customer: _self,
    caregiverUserId: 'usr_cg_1002_u',
    caregiverRef: _refHassan,
    prescriptions: [
      _prescription(
        id: 'px_c1',
        bookingId: 'cb_702',
        uploadedById: _selfUserId,
        mimeType: 'image/jpeg',
        sizeBytes: 684210,
        createdAt: _minutesAgo(34),
      ),
    ],
  ),
  // Physiotherapy course, finished.
  _Appointment(
    visit: _visit(
      id: 'vs_c05',
      bookingId: 'cb_703',
      date: _day(-12),
      start: '11:00',
      end: '12:00',
      status: 'COMPLETED',
      enRouteAt: _daysAgo(12),
      checkInAt: _daysAgo(12),
      checkOutAt: _daysAgo(12),
      createdAt: _daysAgo(42),
      updatedAt: _daysAgo(12),
    ),
    booking: _cb703,
    patient: _ptC3,
    address: _adC1,
    customer: _self,
    caregiverUserId: 'usr_cg_1003_u',
    caregiverRef: _refBilal,
    note: _note(
      visitId: 'vs_c05',
      caregiverId: 'cg_1003',
      summary:
          'Knee flexion now 105 degrees (was 95). Completed quadriceps and '
          'step-up sets. Home programme: 3 sets daily, ice after exercise.',
      submittedAt: _daysAgo(12),
    ),
    review: _review(
      visitId: 'vs_c05',
      customerId: _selfUserId,
      caregiverId: 'cg_1003',
      rating: 5,
      comment: 'Ammi can climb the stairs again. Bilal was patient and clear.',
      createdAt: _daysAgo(11),
    ),
    payments: [
      _visitPayment(
        id: 'pay_c03',
        method: 'CASH',
        status: 'PENDING',
        amount: 220000,
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_c06',
      bookingId: 'cb_703',
      date: _day(-15),
      start: '11:00',
      end: '12:00',
      status: 'COMPLETED',
      enRouteAt: _daysAgo(15),
      checkInAt: _daysAgo(15),
      checkOutAt: _daysAgo(15),
      createdAt: _daysAgo(42),
      updatedAt: _daysAgo(15),
    ),
    booking: _cb703,
    patient: _ptC3,
    address: _adC1,
    customer: _self,
    caregiverUserId: 'usr_cg_1003_u',
    caregiverRef: _refBilal,
    payments: [
      _visitPayment(
        id: 'pay_c04',
        method: 'CARD',
        status: 'REFUNDED',
        amount: 220000,
        paidAt: _daysAgo(15),
      ),
    ],
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_c07',
      bookingId: 'cb_704',
      date: _day(-6),
      start: '14:00',
      end: '15:00',
      status: 'CANCELLED',
      createdAt: _daysAgo(9),
      updatedAt: _daysAgo(7),
    ),
    booking: _cb704,
    patient: _ptC1,
    address: _adC1,
    customer: _self,
    caregiverUserId: 'usr_cg_1005_u',
    caregiverRef: _refUsman,
  ),
  _Appointment(
    visit: _visit(
      id: 'vs_c08',
      bookingId: 'cb_705',
      date: _day(-9),
      start: '20:00',
      end: '21:00',
      status: 'DECLINED',
      lat: '24.81070',
      lng: '67.03110',
      createdAt: _daysAgo(10),
      updatedAt: _daysAgo(10),
    ),
    booking: _cb705,
    patient: _ptC1,
    address: _adC3,
    customer: _self,
    caregiverUserId: 'usr_cg_1006_u',
    caregiverRef: _refMariam,
  ),
  // Doctor home consultation, with a medical order.
  _Appointment(
    visit: _visit(
      id: 'vs_c09',
      bookingId: 'cb_706',
      date: _day(-3),
      start: '11:00',
      end: '12:00',
      status: 'COMPLETED',
      enRouteAt: _daysAgo(3),
      checkInAt: _daysAgo(3),
      checkOutAt: _daysAgo(3),
      lat: '31.51680',
      lng: '74.34290',
      createdAt: _daysAgo(5),
      updatedAt: _daysAgo(3),
    ),
    booking: _cb706,
    patient: _ptC2,
    address: _adC2,
    customer: _self,
    caregiverUserId: 'usr_cg_1002_u',
    caregiverRef: _refHassan,
    note: _note(
      visitId: 'vs_c09',
      caregiverId: 'cg_1002',
      summary:
          'Quarterly review. BP 136/82, weight steady. HbA1c due. Metformin '
          'continued, amlodipine unchanged. Advised a repeat lipid profile '
          'and a two-week home sugar log.',
      submittedAt: _daysAgo(3),
    ),
    review: _review(
      visitId: 'vs_c09',
      customerId: _selfUserId,
      caregiverId: 'cg_1002',
      rating: 5,
      comment:
          'Dr. Hassan took his time and wrote everything down for us. Worth '
          'every rupee.',
      createdAt: _daysAgo(2),
    ),
    payments: [
      _visitPayment(
        id: 'pay_c02',
        method: 'CARD',
        status: 'PAID',
        amount: 350000,
        paidAt: _daysAgo(3),
        customerConfirmedAt: _daysAgo(3),
      ),
    ],
  ),
];

List<Map<String, dynamic>> _cuBookingsFiltered(Map<String, dynamic> q) {
  final rows =
      _bookingRows(_cuAppointments, withPatientAndAddress: false);
  return _filterByStatus(rows, q);
}

/// `GET /customer/bookings/:id` — booking, visits, patient, address, caregiver.
Map<String, dynamic>? _cuBookingDetail(String id) {
  final group = [
    for (final a in _cuAppointments)
      if (a.bookingId == id) a,
  ];
  final rows = group.isNotEmpty ? group : [_cuAppointments.first];
  final head = rows.first;
  return {
    ...head.booking,
    if (group.isEmpty) 'id': id,
    'visits': [for (final a in rows) a.visit],
    'patient': _patientRef(head.patient),
    'address': head.address,
    'caregiver': head.caregiverRef ?? _refAyesha,
    'prescriptions': [
      for (final p in head.prescriptions)
        {
          'id': p['id'],
          'mimeType': p['mimeType'],
          'sizeBytes': p['sizeBytes'],
          'createdAt': p['createdAt'],
          'uploadedById': p['uploadedById'],
        },
    ],
  };
}

/// `GET /customer/visits/:id/location` — the live fix for the EN_ROUTE visit.
Map<String, dynamic> _visitLocation(String visitId) => {
      'visitId': visitId,
      'lat': 31.50920,
      'lng': 74.35640,
      'at': _minutesAgo(1),
      'etaMinutes': 12,
      'estimate': false,
    };

final Map<String, List<Map<String, dynamic>>> _dynamicMedicalOrders = {};

void _saveMedicalOrder(String visitId, Map<String, dynamic> order) {
  final list = _dynamicMedicalOrders.putIfAbsent(
      visitId, () => List<Map<String, dynamic>>.from(_defaultMedicalOrders(visitId)));
  list.insert(0, order);
}

List<Map<String, dynamic>> _defaultMedicalOrders(String visitId) {
  if (visitId == 'vs_c09') {
    return [
      {
        'id': 'mo_01',
        'visitId': 'vs_c09',
        'doctorId': 'cg_1002',
        'patientId': 'pt_c2',
        'diagnosis':
            'Type 2 diabetes mellitus with suboptimal control; essential '
            'hypertension, controlled.',
        'medicines': [
          {
            'name': 'Metformin 1000 mg',
            'dosage': '1 tablet',
            'frequency': 'Twice daily after meals',
            'duration': '90 days',
            'instructions': 'Stop and call if vomiting or loose stools persist.',
          },
          {
            'name': 'Amlodipine 5 mg',
            'dosage': '1 tablet',
            'frequency': 'Once daily at night',
            'duration': '90 days',
            'instructions': null,
          },
          {
            'name': 'Atorvastatin 10 mg',
            'dosage': '1 tablet',
            'frequency': 'Once daily at night',
            'duration': '90 days',
            'instructions': 'Report any muscle aches.',
          },
        ],
        'labTests': [
          {'name': 'HbA1c', 'instructions': 'No fasting needed.'},
          {'name': 'Lipid profile', 'instructions': '12 hours fasting.'},
          {'name': 'Serum creatinine with eGFR', 'instructions': null},
        ],
        'createdAt': _daysAgo(3),
      },
    ];
  }
  return [
    {
      'id': 'mo_${visitId}_01',
      'visitId': visitId,
      'doctorId': 'cg_1002',
      'patientId': 'pt_c2',
      'diagnosis': 'Clinical Consultation & Comprehensive Assessment',
      'medicines': [
        {
          'name': 'Augmentin 625mg',
          'dosage': '1 tablet',
          'frequency': 'Twice daily (12-hourly)',
          'duration': '5 days',
          'instructions': 'Take with or after food',
        },
        {
          'name': 'Panadol (Paracetamol 500mg)',
          'dosage': '1-2 tablets',
          'frequency': 'Every 6-8 hours as needed',
          'duration': '3 days',
          'instructions': 'Maximum 8 tablets per day',
        },
      ],
      'labTests': [
        {'name': 'Complete Blood Count (CBC)', 'instructions': 'Standard venous sample'},
        {'name': 'Fasting Blood Sugar (FBS)', 'instructions': 'Fast 8-10 hours overnight'},
      ],
      'createdAt': _daysAgo(1),
    },
  ];
}

List<Map<String, dynamic>> _medicalOrdersFor(String visitId) {
  return _dynamicMedicalOrders.putIfAbsent(
      visitId, () => List<Map<String, dynamic>>.from(_defaultMedicalOrders(visitId)));
}

Uint8List _generateMedicalOrderPdf(String visitId, String orderId) {
  final orders = _medicalOrdersFor(visitId);
  final match = orders.firstWhere(
    (o) => o['id'] == orderId,
    orElse: () => orders.isNotEmpty
        ? orders.first
        : {
            'id': orderId,
            'visitId': visitId,
            'doctorId': 'cg_1002',
            'patientId': 'pt_c2',
            'diagnosis': 'Clinical Consultation & Comprehensive Review',
            'medicines': const [],
            'labTests': const [],
            'createdAt': DateTime.now().toIso8601String(),
          },
  );

  final rawMeds = match['medicines'] as List? ?? const [];
  final meds = rawMeds.map((m) {
    final map = m is Map ? m : const {};
    return PrescriptionMedicineItem(
      name: map['name'] as String? ?? 'Prescribed Medicine',
      dosage: map['dosage'] as String?,
      frequency: map['frequency'] as String?,
      duration: map['duration'] as String?,
      instructions: map['instructions'] as String?,
    );
  }).toList();

  final rawLabs = match['labTests'] as List? ?? const [];
  final labs = rawLabs.map((l) {
    final map = l is Map ? l : const {};
    return PrescriptionLabItem(
      name: map['name'] as String? ?? 'Lab Investigation',
      instructions: map['instructions'] as String?,
    );
  }).toList();

  return PrescriptionPdfBuilder.buildPdf(
    orderId: match['id'] as String? ?? orderId,
    doctorName: 'Dr. Haris Ali, Consultant Physician',
    doctorLicense: 'PMDC-61204-P',
    doctorQualifications:
        'MBBS, FCPS (Internal Medicine), Consultant Physician',
    patientName: 'Sikandar Hayat',
    patientAgeGender: '68 Yrs / Male',
    visitDate: '16 Nov 2026',
    diagnosis: match['diagnosis'] as String?,
    medicines: meds,
    labTests: labs,
  );
}

// ---- customer payments ----------------------------------------------------

Map<String, dynamic> _cuPayment({
  required String id,
  required _Appointment appointment,
  required String method,
  required String status,
  required int amount,
  String? gatewayRef,
  String? paidAt,
  String? customerConfirmedAt,
  String? caregiverConfirmedAt,
  String? payoutRequestId,
  String? payoutStatus,
  required String createdAt,
}) {
  final commission = (amount * 0.15).round();
  return {
    'id': id,
    'visitId': appointment.id,
    'method': method,
    'status': status,
    'amount': amount,
    'commissionAmount': commission,
    'caregiverAmount': amount - commission,
    'gatewayRef': gatewayRef,
    'paidAt': paidAt,
    'customerConfirmedAt': customerConfirmedAt,
    'caregiverConfirmedAt': caregiverConfirmedAt,
    'confirmationNote': null,
    'payoutRequestId': payoutRequestId,
    'createdAt': createdAt,
    'updatedAt': paidAt ?? createdAt,
    'payoutRequest': payoutRequestId == null
        ? null
        : {'id': payoutRequestId, 'status': payoutStatus ?? 'PAID'},
    'visit': {
      ...appointment.visit,
      'booking': {
        ...appointment.booking,
        'patient': {
          'id': appointment.patient['id'],
          'name': appointment.patient['name'],
        },
        'customer': appointment.customer,
      },
    },
  };
}

final List<Map<String, dynamic>> _cuPayments = [
  _cuPayment(
    id: 'pay_c01',
    appointment: _cuAppointments[2], // vs_c03
    method: 'CASH',
    status: 'PAID',
    amount: 180000,
    paidAt: _daysAgo(2),
    customerConfirmedAt: _daysAgo(2),
    caregiverConfirmedAt: _daysAgo(2),
    payoutRequestId: 'po_04',
    payoutStatus: 'REQUESTED',
    createdAt: _daysAgo(2),
  ),
  _cuPayment(
    id: 'pay_c02',
    appointment: _cuAppointments[8], // vs_c09
    method: 'CARD',
    status: 'PAID',
    amount: 350000,
    gatewayRef: 'pi_3Qk2mock8Lx91',
    paidAt: _daysAgo(3),
    customerConfirmedAt: _daysAgo(3),
    payoutRequestId: 'po_03',
    payoutStatus: 'TRANSFERRED',
    createdAt: _daysAgo(3),
  ),
  _cuPayment(
    id: 'pay_c03',
    appointment: _cuAppointments[4], // vs_c05
    method: 'CASH',
    status: 'PENDING',
    amount: 220000,
    createdAt: _daysAgo(12),
  ),
  _cuPayment(
    id: 'pay_c04',
    appointment: _cuAppointments[5], // vs_c06
    method: 'CARD',
    status: 'REFUNDED',
    amount: 220000,
    gatewayRef: 'pi_3Qj8mock2Ra47',
    paidAt: _daysAgo(15),
    createdAt: _daysAgo(15),
  ),
];

// ===========================================================================
// SHARED FIXTURES (both roles hit these paths)
// ===========================================================================

Map<String, dynamic> _notification({
  required String id,
  required String event,
  required String title,
  required String body,
  required Map<String, dynamic> payload,
  required String sentAt,
  String? readAt,
}) =>
    {
      'id': id,
      'userId': _selfUserId,
      'channel': 'PUSH',
      'event': event,
      'payload': payload,
      'status': 'SENT',
      'title': title,
      'body': body,
      'sentAt': sentAt,
      'readAt': readAt,
      'createdAt': sentAt,
    };

final List<Map<String, dynamic>> _notifications = [
  _notification(
    id: 'nt_01',
    event: 'visit.en_route',
    title: 'Your caregiver is on the way',
    body: 'Ayesha Siddiqui is en route and should arrive in about 12 minutes.',
    payload: {'visitId': 'vs_c01'},
    sentAt: _minutesAgo(8),
  ),
  _notification(
    id: 'nt_02',
    event: 'booking.requested',
    title: 'New booking request',
    body: 'Kashif Raza requested a nursing visit for tomorrow, 08:00-09:00.',
    payload: {'bookingId': 'bk_601'},
    sentAt: _minutesAgo(45),
  ),
  _notification(
    id: 'nt_03',
    event: 'payment.paid',
    title: 'Payment received',
    body: 'Rs 3,500 for the visit on '
        '${_day(-3)} has been marked paid.',
    payload: {'paymentId': 'pay_c02'},
    sentAt: _daysAgo(3),
    readAt: _daysAgo(3),
  ),
  _notification(
    id: 'nt_04',
    event: 'review.received',
    title: 'You received a 5-star review',
    body: '"Sana baji explained every step to my brother." — Shahzad Alam',
    payload: {'visitId': 'vs_911'},
    sentAt: _daysAgo(7),
  ),
  _notification(
    id: 'nt_05',
    event: 'booking.cancelled',
    title: 'Booking cancelled',
    body: 'The visit on ${_day(-5)} at 11:00 was cancelled by the family.',
    payload: {'bookingId': 'bk_507'},
    sentAt: _daysAgo(6),
    readAt: _daysAgo(6),
  ),
  _notification(
    id: 'nt_06',
    event: 'payout.transferred',
    title: 'Payout transferred',
    body: 'Rs 9,180 was transferred to HBL ****4321. Please confirm receipt.',
    payload: {'payoutRequestId': 'po_03'},
    sentAt: _daysAgo(2),
  ),
  _notification(
    id: 'nt_07',
    event: 'visit.scheduled',
    title: 'Visit scheduled',
    body: 'Next nursing visit on ${_day(2)} at 17:00.',
    payload: {'visitId': 'vs_c02'},
    sentAt: _daysAgo(13),
    readAt: _daysAgo(13),
  ),
];

List<Map<String, dynamic>> _notificationsFiltered(Map<String, dynamic> q) {
  final channel = _qStr(q, 'channel');
  final unread = _qStr(q, 'unread');
  return [
    for (final n in _notifications)
      if ((channel == null || n['channel'] == channel) &&
          (unread != 'true' || n['readAt'] == null))
        n,
  ];
}

final List<Map<String, dynamic>> _notificationPrefs = [
  {'channel': 'PUSH', 'enabled': true},
  {'channel': 'SMS', 'enabled': true},
  {'channel': 'WHATSAPP', 'enabled': false},
  {'channel': 'EMAIL', 'enabled': true},
];

final List<Map<String, dynamic>> _disputes = [
  {
    'id': 'dp_01',
    'visitId': 'vs_c06',
    'raisedById': _selfUserId,
    'againstUserId': 'usr_cg_1003_u',
    'description':
        'The session on ${_day(-15)} ended after 25 minutes but was billed '
        'as a full visit.',
    'status': 'RESOLVED',
    'resolutionNote': 'Refunded in full to the original card on '
        '${_day(-13)}.',
    'resolvedById': 'usr_admin_01',
    'resolvedAt': _daysAgo(13),
    'createdAt': _daysAgo(14),
    'updatedAt': _daysAgo(13),
  },
  {
    'id': 'dp_02',
    'visitId': 'vs_901',
    'raisedById': 'usr_cu_201',
    'againstUserId': _selfUserId,
    'description':
        'Family says the caregiver arrived 40 minutes after the booked '
        'window today.',
    'status': 'OPEN',
    'resolutionNote': null,
    'resolvedById': null,
    'resolvedAt': null,
    'createdAt': _minutesAgo(90),
    'updatedAt': _minutesAgo(90),
  },
];

// ===========================================================================
// CHAT FIXTURES (role-shared `/chat/*` and `/bookings/:id/messages*`)
//
// The threads are a small mutable store: sending a message appends to it,
// marking a conversation read zeroes its unread count, and reactions/deletes
// edit the stored message — so the screens behave like a real inbox during a
// review. Media *uploads* still pass through to the real API.
// ===========================================================================

DateTime _tAgo(int minutes) => _now.subtract(Duration(minutes: minutes));

DateTime _tOn(int daysAgo, int hour, int minute) =>
    DateTime(_now.year, _now.month, _now.day - daysAgo, hour, minute);

String _stamp(DateTime at) => at.toUtc().toIso8601String();

/// Counter for the ids of anything created during the session.
int _chatSeq = 1;

Map<String, dynamic> _reaction(String userId, String emoji, DateTime at) => {
      'id': 'mr_${_chatSeq++}',
      'userId': userId,
      'emoji': emoji,
      'createdAt': _stamp(at),
    };

/// A stored chat message (the contract's `present()` shape).
Map<String, dynamic> _cm(
  String id,
  String bookingId,
  String senderId,
  DateTime at,
  String? body, {
  String type = 'TEXT',
  String? url,
  String? mimeType,
  int? sizeBytes,
  DateTime? readAt,
  DateTime? editedAt,
  DateTime? deletedAt,
  String? replyToId,
  Map<String, dynamic>? replyTo,
  List<Map<String, dynamic>> reactions = const [],
}) =>
    {
      'id': id,
      'bookingId': bookingId,
      'senderId': senderId,
      'type': type,
      'body': body,
      'mimeType': mimeType,
      'sizeBytes': sizeBytes,
      'replyToId': replyToId,
      'editedAt': editedAt == null ? null : _stamp(editedAt),
      'deletedAt': deletedAt == null ? null : _stamp(deletedAt),
      'readAt': readAt == null ? null : _stamp(readAt),
      'createdAt': _stamp(at),
      'url': url,
      'reactions': [...reactions],
      'replyTo': replyTo,
    };

/// The `replyTo` preview the API embeds for a quoted message.
Map<String, dynamic> _replyPreview(Map<String, dynamic> m) => {
      'id': m['id'],
      'senderId': m['senderId'],
      'type': m['type'],
      'body': m['body'],
      'deletedAt': m['deletedAt'],
    };

/// Images point at a public placeholder so the bubble shows a real photo when
/// the machine is online; offline the UI's own `errorBuilder` fallback renders.
String _photo(String seed) => 'https://picsum.photos/seed/$seed/720/540';

const _fileUrl = 'https://files.caresaath.example/mock/attachment';

// ---- thread: Imran Qureshi (caregiver side, booking bk_501) ---------------

List<Map<String, dynamic>> _threadImran() {
  const me = _selfUserId;
  const them = 'usr_cu_201';
  const bk = 'bk_501';

  final rx = _cm('cm_a05', bk, them, _tOn(3, 9, 41),
      'Took it again after she rested — 138/88.',
      reactions: [_reaction(me, '\u{1F44D}', _tOn(3, 9, 42))]);
  final script = _cm('cm_a11', bk, them, _tOn(1, 17, 55),
      'This is the new prescription the neurologist wrote.',
      type: 'IMAGE',
      url: _photo('caresaath-rx-1'),
      mimeType: 'image/jpeg',
      sizeBytes: 842311);

  return [
    _cm('cm_a01', bk, them, _tOn(3, 9, 12),
        'Sister Sana, Ammi\'s BP machine is showing 150/95 this morning. Should we be worried?'),
    _cm('cm_a02', bk, me, _tOn(3, 9, 20),
        'Walaikum salam. One reading of 150/95 is not an emergency, but let\'s watch it properly.',
        readAt: _tOn(3, 9, 25)),
    _cm('cm_a03', bk, me, _tOn(3, 9, 21),
        'Please take it again after she has rested ten minutes — sitting, arm resting on the table.',
        readAt: _tOn(3, 9, 25)),
    _cm('cm_a04', bk, me, _tOn(3, 9, 22),
        'Write the reading in the diary and I\'ll check the trend on Friday.',
        readAt: _tOn(3, 9, 25)),
    rx,
    _cm('cm_a06', bk, me, _tOn(3, 9, 43),
        'That\'s much better. Keep the evening amlodipine at the same time every day.',
        readAt: _tOn(3, 9, 50)),
    _cm('cm_a07', bk, them, _tOn(1, 8, 5),
        'Can you come a little earlier tomorrow? Her physiotherapist arrives at 10.'),
    _cm('cm_a08', bk, me, _tOn(1, 8, 31),
        'I can start at 08:30 instead of 09:00 — that still gives us the full hour.',
        readAt: _tOn(1, 8, 38)),
    _cm('cm_a09', bk, me, _tOn(1, 8, 32), 'Does that work for you?',
        readAt: _tOn(1, 8, 38)),
    _cm('cm_a10', bk, them, _tOn(1, 8, 40), 'Perfect, JazzakAllah khair.'),
    script,
    _cm('cm_a12', bk, me, _tOn(1, 18, 2),
        'Received. Clopidogrel 75 mg at night — I\'ll add it to her chart and watch for bruising.',
        readAt: _tOn(1, 18, 20),
        replyToId: script['id'] as String,
        replyTo: _replyPreview(script)),
    _cm('cm_a13', bk, them, _tAgo(300), 'Good morning, she slept well last night.'),
    _cm('cm_a14', bk, me, _tAgo(295),
        'Good morning! That\'s a good sign. I\'m leaving for your place now.',
        readAt: _tAgo(290)),
    _cm('cm_a15', bk, me, _tAgo(240),
        'This week\'s BP and sugar log, in case your brother wants to see it.',
        type: 'FILE',
        url: _fileUrl,
        mimeType: 'application/pdf',
        sizeBytes: 214537,
        readAt: _tAgo(235)),
    _cm('cm_a16', bk, them, _tAgo(238),
        'Got it, thank you. He is a doctor in Dubai, he will look at it tonight.'),
    _cm('cm_a17', bk, me, _tAgo(120),
        'Visit done. BP 138/86, pulse 78, no swelling in the hands. Full notes are in the app.',
        readAt: _tAgo(115),
        editedAt: _tAgo(118)),
    _cm('cm_a18', bk, me, _tAgo(115), null, deletedAt: _tAgo(110)),
    _cm('cm_a19', bk, them, _tAgo(100), null,
        type: 'VOICE',
        url: _fileUrl,
        mimeType: 'audio/m4a',
        sizeBytes: 96430),
    _cm('cm_a20', bk, me, _tAgo(95),
        'Listened to it. A little ankle swelling by evening is expected — keep her legs raised on a pillow.'),
    _cm('cm_a21', bk, them, _tAgo(12),
        'Sister, she is refusing the evening dose again. Any suggestion?'),
    _cm('cm_a22', bk, them, _tAgo(8),
        'Also, should the inhaler be given before or after dinner?'),
  ];
}

// ---- thread: Ayesha Siddiqui (customer side, booking cb_701) -------------

List<Map<String, dynamic>> _threadAyesha() {
  const me = _selfUserId;
  const them = 'usr_cg_1001_u';
  const bk = 'cb_701';

  final plan = _cm('cm_b05', bk, them, _tOn(5, 10, 40),
      'Let\'s shift dinner to 8pm for a week and check the fasting sugar again. I\'ve noted it in the plan.',
      reactions: [_reaction(me, '\u{1F44D}', _tOn(5, 10, 44))]);
  final wound = _cm('cm_b09', bk, them, _tOn(1, 16, 20),
      'His wound site today — healing well, no redness.',
      type: 'IMAGE',
      url: _photo('caresaath-wound-1'),
      mimeType: 'image/jpeg',
      sizeBytes: 764102);

  return [
    _cm('cm_b01', bk, me, _tOn(5, 10, 2),
        'Assalam o alaikum Ayesha. Abu\'s fasting sugar was 178 this morning.',
        readAt: _tOn(5, 10, 15)),
    _cm('cm_b02', bk, them, _tOn(5, 10, 21),
        'Walaikum salam. Did he eat dinner late last night?'),
    _cm('cm_b03', bk, them, _tOn(5, 10, 22),
        'A late, heavy dinner often pushes the fasting reading up.'),
    _cm('cm_b04', bk, me, _tOn(5, 10, 35), 'Yes, around 11pm after guests left.',
        readAt: _tOn(5, 10, 37)),
    plan,
    _cm('cm_b06', bk, me, _tOn(1, 9, 15),
        'Can we move Friday\'s visit to Saturday? We have a family event.',
        readAt: _tOn(1, 9, 40)),
    _cm('cm_b07', bk, them, _tOn(1, 9, 48),
        'Saturday 5pm works for me. Please reschedule in the app so the slot is held.'),
    _cm('cm_b08', bk, me, _tOn(1, 9, 50), 'Done, thank you.',
        readAt: _tOn(1, 9, 55)),
    wound,
    _cm('cm_b10', bk, me, _tOn(1, 16, 31),
        'Alhamdulillah. Should we still change the dressing daily?',
        readAt: _tOn(1, 16, 32),
        replyToId: wound['id'] as String,
        replyTo: _replyPreview(wound)),
    _cm('cm_b11', bk, them, _tOn(1, 16, 33),
        'Every other day is enough now. I\'ll bring the dressing packs.'),
    _cm('cm_b12', bk, them, _tAgo(260),
        'Good morning, I\'m on my way for today\'s visit.'),
    _cm('cm_b13', bk, me, _tAgo(255), 'Great — the gate code is 1180#.',
        readAt: _tAgo(252)),
    _cm('cm_b14', bk, me, _tAgo(250),
        'Call me if the guard gives you any trouble.',
        readAt: _tAgo(252)),
    _cm('cm_b15', bk, them, _tAgo(180),
        'Updated care plan from the physiotherapist.',
        type: 'FILE',
        url: _fileUrl,
        mimeType: 'application/pdf',
        sizeBytes: 331204),
    _cm('cm_b16', bk, me, _tAgo(90),
        'Received, I\'ll print it and put a copy by his bed.'),
    _cm('cm_b17', bk, them, _tAgo(45), null,
        type: 'VOICE',
        url: _fileUrl,
        mimeType: 'audio/m4a',
        sizeBytes: 72118),
    _cm('cm_b18', bk, them, _tAgo(40),
        'Also he has finished the metformin strip — please arrange a refill before Friday.'),
  ];
}

// ---- thread: Hira Baig (caregiver side, bookings bk_502 + bk_508) --------

List<Map<String, dynamic>> _threadHira() {
  const me = _selfUserId;
  const them = 'usr_cu_202';
  const bk = 'bk_502';
  const old = 'bk_508';

  final thanks = _cm('cm_c09', bk, them, _tOn(2, 11, 2),
      'Thank you so much, you are very gentle with the dressing.',
      reactions: [_reaction(me, '\u{2764}\u{FE0F}', _tOn(2, 11, 4))]);
  final check = _cm('cm_c13', bk, them, _tOn(1, 17, 45),
      'Does this look normal to you?',
      type: 'IMAGE',
      url: _photo('caresaath-dressing-1'),
      mimeType: 'image/jpeg',
      sizeBytes: 612440);

  return [
    _cm('cm_c01', old, them, _tOn(9, 11, 5),
        'Sister, the dressing got wet during wudhu. Is that a problem?'),
    _cm('cm_c02', old, me, _tOn(9, 11, 18),
        'Keep it dry where you can. I\'ll change it when I come at 10.',
        readAt: _tOn(9, 11, 30)),
    _cm('cm_c03', old, me, _tOn(9, 11, 19),
        'If it feels damp, pat it with clean gauze — please don\'t rub it.',
        readAt: _tOn(9, 11, 30)),
    _cm('cm_c04', old, them, _tOn(9, 11, 40), 'Okay, done.'),
    _cm('cm_c05', bk, me, _tOn(2, 9, 30), 'I\'m outside — which flat number again?',
        readAt: _tOn(2, 9, 32)),
    _cm('cm_c06', bk, them, _tOn(2, 9, 33), '4-B, first floor. The lift is on the right.'),
    _cm('cm_c07', bk, me, _tOn(2, 10, 40),
        'Dressing changed. Wound is clean and dry, temperature 98.4 F.',
        readAt: _tOn(2, 10, 55)),
    _cm('cm_c08', bk, me, _tOn(2, 10, 41),
        'Discharge instructions with the next dressing dates.',
        type: 'FILE',
        url: _fileUrl,
        mimeType: 'application/pdf',
        sizeBytes: 158220,
        readAt: _tOn(2, 10, 55)),
    thanks,
    _cm('cm_c10', bk, them, _tOn(1, 14, 12),
        'Can I take a shower now, or still a sponge bath?'),
    _cm('cm_c11', bk, me, _tOn(1, 14, 30),
        'Sponge bath until day twelve, then a short shower with the wound covered.',
        readAt: _tOn(1, 14, 40)),
    _cm('cm_c12', bk, me, _tOn(1, 14, 31), 'No soaking in a tub for now.',
        readAt: _tOn(1, 14, 40)),
    check,
    _cm('cm_c14', bk, me, _tOn(1, 18, 2),
        'Yes — that is healthy granulation tissue. Nothing to worry about.',
        replyToId: check['id'] as String,
        replyTo: _replyPreview(check)),
    _cm('cm_c15', bk, them, _tOn(1, 18, 10), 'Shukriya, Allah aap ko khush rakhe.'),
  ];
}

// ---- thread: Dr. Hassan Raza (customer side, cb_702 + cb_706) ------------

List<Map<String, dynamic>> _threadHassan() {
  const me = _selfUserId;
  const them = 'usr_cg_1002_u';
  const bk = 'cb_702';
  const old = 'cb_706';

  final booked = _cm('cm_d09', old, me, _tOn(4, 10, 52),
      'I\'ve booked you for the home visit on Tuesday at 11.',
      readAt: _tOn(4, 10, 55),
      reactions: [_reaction(them, '\u{1F44D}', _tOn(4, 10, 58))]);
  final hba1c = _cm('cm_d13', old, me, _tOn(3, 12, 26),
      'Should the HbA1c be done fasting?',
      readAt: _tOn(3, 12, 30), editedAt: _tOn(3, 12, 27));

  return [
    _cm('cm_d01', old, me, _tOn(12, 19, 40),
        'Doctor sahib, Abu\'s BP has been around 140/90 for three days.',
        readAt: _tOn(12, 20, 10)),
    _cm('cm_d02', old, them, _tOn(12, 20, 15),
        'Is he taking the amlodipine in the morning or at night?'),
    _cm('cm_d03', old, me, _tOn(12, 20, 20), 'Morning, with breakfast.',
        readAt: _tOn(12, 20, 22)),
    _cm('cm_d04', old, them, _tOn(12, 20, 24),
        'Shift it to bedtime and send me a week of readings.'),
    _cm('cm_d05', old, them, _tOn(12, 20, 25),
        'Also keep salt under half a teaspoon a day — no pickles or papad.'),
    _cm('cm_d06', old, me, _tOn(4, 10, 5), 'A week of BP readings, as you asked.',
        type: 'FILE',
        url: _fileUrl,
        mimeType: 'application/pdf',
        sizeBytes: 96418,
        readAt: _tOn(4, 10, 30)),
    _cm('cm_d07', old, them, _tOn(4, 10, 40),
        'Good — the night dose is working. Average is 132/84.'),
    _cm('cm_d08', old, them, _tOn(4, 10, 41),
        'Let\'s keep this regimen and review it at the visit.'),
    booked,
    _cm('cm_d10', old, them, _tOn(3, 9, 30),
        'I\'ll reach by 11 — slight traffic on Jail Road.'),
    _cm('cm_d11', old, them, _tOn(3, 12, 20),
        'Prescription and lab orders are uploaded in the app.'),
    _cm('cm_d12', old, me, _tOn(3, 12, 25), 'Received, JazzakAllah khair.',
        readAt: _tOn(3, 12, 30)),
    hba1c,
    _cm('cm_d14', old, them, _tOn(3, 12, 40),
        'No fasting for HbA1c. Only the lipid profile needs twelve hours.',
        replyToId: hba1c['id'] as String, replyTo: _replyPreview(hba1c)),
    _cm('cm_d15', bk, me, _tOn(3, 12, 42),
        'Understood. I\'ve also requested a follow-up for tomorrow evening.'),
    _cm('cm_d16', old, them, _tOn(3, 18, 5),
        'Here is the diet chart page I mentioned.',
        type: 'IMAGE',
        url: _photo('caresaath-diet-1'),
        mimeType: 'image/jpeg',
        sizeBytes: 489221),
  ];
}

// ---- thread: Tariq Mehmood (caregiver side, bk_503 + bk_507) -------------

List<Map<String, dynamic>> _threadTariq() {
  const me = _selfUserId;
  const them = 'usr_cu_203';
  const bk = 'bk_503';
  const cancelled = 'bk_507';

  final heel = _cm('cm_e04', bk, them, _tOn(20, 9, 20), 'Photo attached.',
      type: 'IMAGE',
      url: _photo('caresaath-heel-1'),
      mimeType: 'image/jpeg',
      sizeBytes: 701552);
  final thanks = _cm('cm_e10', cancelled, them, _tOn(7, 16, 40),
      'JazzakAllah khair, you have been very understanding.',
      reactions: [_reaction(me, '\u{1F64F}', _tOn(7, 16, 45))]);

  return [
    _cm('cm_e01', bk, them, _tOn(20, 8, 50),
        'Sister, Abba\'s heel dressing has a yellow stain today.'),
    _cm('cm_e02', bk, me, _tOn(20, 9, 5),
        'Some yellow slough is normal. A bad smell or increasing pain is not.',
        readAt: _tOn(20, 9, 12)),
    _cm('cm_e03', bk, me, _tOn(20, 9, 6), 'Can you send me a photo in daylight?',
        readAt: _tOn(20, 9, 12)),
    heel,
    _cm('cm_e05', bk, me, _tOn(20, 9, 35),
        'That is slough, not infection. I\'ll debride it gently at the next visit.',
        readAt: _tOn(20, 9, 40),
        replyToId: heel['id'] as String,
        replyTo: _replyPreview(heel)),
    _cm('cm_e06', bk, me, _tOn(20, 9, 36),
        'Please keep the heel off the mattress — use the pillow I showed you.',
        readAt: _tOn(20, 9, 40)),
    _cm('cm_e07', cancelled, them, _tOn(7, 16, 10),
        'We have to cancel Monday — he is being admitted for an angiography.'),
    _cm('cm_e08', cancelled, me, _tOn(7, 16, 22),
        'No problem at all. Please share the discharge summary when you are back.',
        readAt: _tOn(7, 16, 30)),
    _cm('cm_e09', cancelled, me, _tOn(7, 16, 23),
        'I\'ll keep the Wednesday slot open for him.',
        readAt: _tOn(7, 16, 30)),
    thanks,
    _cm('cm_e11', bk, them, _tOn(6, 11, 2), 'Discharge summary from the hospital.',
        type: 'FILE',
        url: _fileUrl,
        mimeType: 'application/pdf',
        sizeBytes: 1248903),
    _cm('cm_e12', bk, me, _tOn(6, 11, 30),
        'Read it — two stents and he is on clopidogrel now. I\'ll be extra careful with bleeding at dressing changes.',
        readAt: _tOn(6, 11, 45)),
    _cm('cm_e13', bk, me, _tOn(6, 11, 31),
        'No aspirin-based painkillers without the doctor\'s approval.',
        readAt: _tOn(6, 11, 45)),
    _cm('cm_e14', bk, them, _tOn(6, 14, 5), null,
        type: 'VOICE',
        url: _fileUrl,
        mimeType: 'audio/m4a',
        sizeBytes: 118770),
    _cm('cm_e15', bk, me, _tOn(6, 14, 20),
        'Yes — Wednesday 12:30 as usual. See you then, InshaAllah.'),
  ];
}

// ---- thread: Shahzad Alam (caregiver side, finished → read-only) ---------

List<Map<String, dynamic>> _threadShahzad() {
  const me = _selfUserId;
  const them = 'usr_cu_206';
  const bk = 'bk_506';

  final surgeonNote = _cm('cm_f03', bk, them, _tOn(14, 10, 48),
      'This is the surgeon\'s note.',
      type: 'IMAGE',
      url: _photo('caresaath-note-1'),
      mimeType: 'image/jpeg',
      sizeBytes: 553009);
  final ok = _cm('cm_f11', bk, them, _tOn(10, 10, 2), 'Okay sister, understood.',
      reactions: [_reaction(me, '\u{1F44D}', _tOn(10, 10, 5))]);

  return [
    _cm('cm_f01', bk, them, _tOn(14, 10, 15),
        'Assalam o alaikum. My brother\'s leg surgery was five weeks ago and the sutures are still in.'),
    _cm('cm_f02', bk, me, _tOn(14, 10, 30),
        'Walaikum salam. Sutures that old should come out. Has the surgeon cleared it?',
        readAt: _tOn(14, 10, 45)),
    surgeonNote,
    _cm('cm_f04', bk, me, _tOn(14, 11, 0),
        'Clear — removal after six weeks. I can do it on the 18th.',
        readAt: _tOn(14, 11, 10),
        replyToId: surgeonNote['id'] as String,
        replyTo: _replyPreview(surgeonNote)),
    _cm('cm_f05', bk, me, _tOn(14, 11, 1),
        'Please keep the area dry until then — no soaking.',
        readAt: _tOn(14, 11, 10)),
    _cm('cm_f06', bk, them, _tOn(14, 11, 20), 'Booked it. JazzakAllah khair.'),
    _cm('cm_f07', bk, them, _tOn(10, 9, 5),
        'He says there is itching around the stitches.'),
    _cm('cm_f08', bk, me, _tOn(10, 9, 30),
        'Itching is usually a sign of healing, not infection.',
        readAt: _tOn(10, 9, 40)),
    _cm('cm_f09', bk, me, _tOn(10, 9, 31),
        'Tell him not to scratch — a cold compress for five minutes helps.',
        readAt: _tOn(10, 9, 40)),
    _cm('cm_f10', bk, me, _tOn(10, 9, 33),
        'Call me straight away if you see pus or red streaks on the skin.',
        readAt: _tOn(10, 9, 40)),
    ok,
    _cm('cm_f12', bk, me, _tOn(9, 16, 40),
        'Sutures removed. Wound edges are well apposed with no discharge.',
        readAt: _tOn(9, 16, 55)),
    _cm('cm_f13', bk, me, _tOn(9, 16, 41),
        'Home exercise sheet for the next three weeks.',
        type: 'FILE',
        url: _fileUrl,
        mimeType: 'application/pdf',
        sizeBytes: 274880),
    _cm('cm_f14', bk, them, _tOn(9, 17, 10),
        'Thank you so much — you were very gentle with him.'),
    _cm('cm_f15', bk, them, _tOn(9, 17, 12),
        'I have left you a five-star review on the app.'),
  ];
}

List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> msgs) {
  msgs.sort((a, b) =>
      (a['createdAt'] as String).compareTo(b['createdAt'] as String));
  return msgs;
}

/// Thread store, keyed by counterpart user id and held oldest-first.
final Map<String, List<Map<String, dynamic>>> _chatThreads = {
  'usr_cu_201': _sorted(_threadImran()),
  'usr_cg_1001_u': _sorted(_threadAyesha()),
  'usr_cu_202': _sorted(_threadHira()),
  'usr_cg_1002_u': _sorted(_threadHassan()),
  'usr_cu_203': _sorted(_threadTariq()),
  'usr_cu_206': _sorted(_threadShahzad()),
};

/// Inbox row metadata; `lastMessage` / `lastActivityAt` are derived from the
/// store so the inbox stays truthful after sending or reading.
class _Convo {
  _Convo({
    required this.counterpartUserId,
    required this.name,
    required this.caregiverId,
    required this.bookingIds,
    this.activeBookingId,
    this.unreadCount = 0,
  });

  final String counterpartUserId;
  final String name;
  final String caregiverId;
  final List<String> bookingIds;

  /// Null = the relationship ended, so the thread is read-only.
  final String? activeBookingId;
  int unreadCount;

  Map<String, dynamic> toJson() {
    final thread = _chatThreads[counterpartUserId] ?? const [];
    final last = thread.isEmpty ? null : thread.last;
    return {
      'counterpartUserId': counterpartUserId,
      'counterpartName': name,
      'caregiverId': caregiverId,
      'bookingIds': bookingIds,
      'activeBookingId': activeBookingId,
      'lastMessage': last,
      'unreadCount': unreadCount,
      'lastActivityAt': last?['createdAt'],
    };
  }
}

final List<_Convo> _convos = [
  _Convo(
    counterpartUserId: 'usr_cu_201',
    name: 'Imran Qureshi',
    caregiverId: _selfCaregiverId,
    bookingIds: ['bk_501'],
    activeBookingId: 'bk_501',
    unreadCount: 2,
  ),
  _Convo(
    counterpartUserId: 'usr_cg_1001_u',
    name: 'Ayesha Siddiqui',
    caregiverId: 'cg_1001',
    bookingIds: ['cb_701'],
    activeBookingId: 'cb_701',
    unreadCount: 1,
  ),
  _Convo(
    counterpartUserId: 'usr_cu_202',
    name: 'Hira Baig',
    caregiverId: _selfCaregiverId,
    bookingIds: ['bk_502', 'bk_508'],
    activeBookingId: 'bk_502',
  ),
  _Convo(
    counterpartUserId: 'usr_cg_1002_u',
    name: 'Dr. Hassan Raza',
    caregiverId: 'cg_1002',
    bookingIds: ['cb_702', 'cb_706'],
    activeBookingId: 'cb_702',
  ),
  _Convo(
    counterpartUserId: 'usr_cu_203',
    name: 'Tariq Mehmood',
    caregiverId: _selfCaregiverId,
    bookingIds: ['bk_503', 'bk_507'],
    activeBookingId: 'bk_503',
  ),
  _Convo(
    counterpartUserId: 'usr_cu_206',
    name: 'Shahzad Alam',
    caregiverId: _selfCaregiverId,
    bookingIds: ['bk_506', 'bk_510'],
  ),
];

/// `GET /chat/conversations` — a bare array, most recent first.
List<Map<String, dynamic>> _conversationsJson() {
  final rows = [for (final c in _convos) c.toJson()];
  rows.sort((a, b) => ((b['lastActivityAt'] as String?) ?? '')
      .compareTo((a['lastActivityAt'] as String?) ?? ''));
  return rows;
}

/// `GET /chat/conversations/:counterpartUserId/messages` — newest-first.
List<Map<String, dynamic>> _chatThread(String counterpartUserId) {
  final thread = _chatThreads[counterpartUserId];
  if (thread == null) return const [];
  return thread.reversed.toList();
}

/// `GET /bookings/:bookingId/messages` — newest-first, that booking only.
List<Map<String, dynamic>> _bookingMessages(String bookingId) {
  final rows = <Map<String, dynamic>>[
    for (final thread in _chatThreads.values)
      for (final m in thread)
        if (m['bookingId'] == bookingId) m,
  ];
  rows.sort((a, b) =>
      (b['createdAt'] as String).compareTo(a['createdAt'] as String));
  return rows;
}

/// `PATCH /chat/conversations/:counterpartUserId/read` — `{ updated }`.
Map<String, dynamic> _markConversationRead(String counterpartUserId) {
  for (final c in _convos) {
    if (c.counterpartUserId == counterpartUserId) c.unreadCount = 0;
  }
  final stamp = _stamp(DateTime.now());
  var updated = 0;
  for (final m in _chatThreads[counterpartUserId] ?? const []) {
    if (m['senderId'] != _selfUserId && m['readAt'] == null) {
      m['readAt'] = stamp;
      updated++;
    }
  }
  return {'updated': updated};
}

/// `POST /bookings/:bookingId/messages` — echoes the posted body back as a
/// freshly created message and keeps it in the thread.
Map<String, dynamic> _sendChatMessage(String bookingId, Map<dynamic, dynamic> body) {
  final key = _convos
      .firstWhere((c) => c.bookingIds.contains(bookingId),
          orElse: () => _convos.first)
      .counterpartUserId;
  final thread = _chatThreads[key]!;
  final replyToId = body['replyToId'] as String?;
  Map<String, dynamic>? replyTo;
  if (replyToId != null) {
    for (final m in thread) {
      if (m['id'] == replyToId) replyTo = _replyPreview(m);
    }
  }
  final message = _cm(
    'cm_sent_${_chatSeq++}',
    bookingId,
    _selfUserId,
    DateTime.now(),
    (body['body'] as String?) ?? '',
    replyToId: replyToId,
    replyTo: replyTo,
  );
  thread.add(message);
  return message;
}

/// `POST /bookings/:bookingId/messages/:messageId/reactions` — toggle.
Map<String, dynamic> _toggleReaction(String messageId, Map<dynamic, dynamic> body) {
  final emoji = (body['emoji'] as String?) ?? '\u{1F44D}';
  for (final thread in _chatThreads.values) {
    for (final m in thread) {
      if (m['id'] != messageId) continue;
      final list = <Map<String, dynamic>>[
        for (final r in (m['reactions'] as List))
          (r as Map).cast<String, dynamic>(),
      ];
      final mine = list.indexWhere(
          (r) => r['userId'] == _selfUserId && r['emoji'] == emoji);
      if (mine >= 0) {
        list.removeAt(mine);
        m['reactions'] = list;
        return {'ok': true, 'action': 'removed'};
      }
      list.add(_reaction(_selfUserId, emoji, DateTime.now()));
      m['reactions'] = list;
      return {'ok': true, 'action': 'added'};
    }
  }
  return {'ok': true, 'action': 'added'};
}

/// `DELETE /bookings/:bookingId/messages/:messageId` — the tombstone.
Map<String, dynamic> _deleteChatMessage(String bookingId, String messageId) {
  final stamp = _stamp(DateTime.now());
  for (final thread in _chatThreads.values) {
    for (final m in thread) {
      if (m['id'] != messageId) continue;
      m['deletedAt'] = stamp;
      m['body'] = null;
      m['url'] = null;
      m['mimeType'] = null;
      m['sizeBytes'] = null;
      return m;
    }
  }
  return _cm(messageId, bookingId, _selfUserId, DateTime.now(), null,
      deletedAt: DateTime.now());
}

final List<Map<String, dynamic>> _safetyReports = [
  {
    'id': 'si_01',
    'visitId': 'vs_913',
    'reportedById': _selfUserId,
    'source': 'CAREGIVER_REPORT',
    'description':
        'Street lighting on the approach was out and a stray dog pack was '
        'blocking the lane after dark.',
    'priority': 'MEDIUM',
    'status': 'RESOLVED',
    'assignedAdminId': 'usr_admin_01',
    'resolvedAt': _daysAgo(18),
    'createdAt': _daysAgo(20),
    'updatedAt': _daysAgo(18),
  },
];
