import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/network/api_error.dart';
import 'package:caresaath/core/network/dio_client.dart';
import 'package:caresaath/core/session/secure_storage.dart';
import 'package:caresaath/core/session/session_store.dart';

// --- helpers ---------------------------------------------------------------

String _seg(Map<String, dynamic> m) =>
    base64Url.encode(utf8.encode(json.encode(m))).replaceAll('=', '');
String jwt(int expEpoch) =>
    'h.${_seg({'sub': 'u', 'role': 'CUSTOMER', 'exp': expEpoch})}.s';
int get _now => DateTime.now().millisecondsSinceEpoch ~/ 1000;
String get expiredJwt => jwt(_now - 100);
String get freshJwt => jwt(_now + 3600);

class _Kv implements SecureKv {
  final Map<String, String> m = {};
  @override
  Future<String?> read(String k) async => m[k];
  @override
  Future<void> write(String k, String v) async => m[k] = v;
  @override
  Future<void> delete(String k) async => m.remove(k);
}

/// Routes requests to a caller-supplied handler returning (status, jsonBody).
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  final (int, Object?) Function(RequestOptions o) handler;
  final List<String> hits = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? rs,
    Future<void>? cancel,
  ) async {
    hits.add(options.path);
    final (status, body) = handler(options);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<SessionStore> storeWith(String access, String refresh) async {
  final kv = _Kv();
  final s = await SessionStore.create('k', kv: kv);
  await s.set(
    Session(accessToken: access, refreshToken: refresh, phone: '+92'),
  );
  return s;
}

Matcher throwsApiError(int status) => throwsA(
  isA<DioException>().having(
    (e) => e.error,
    'error',
    isA<ApiError>().having((a) => a.status, 'status', status),
  ),
);

void main() {
  test('preemptively refreshes an expired access token before the request', () async {
    final store = await storeWith(expiredJwt, 'r1');
    // Freeze the token once: `freshJwt` derives `exp` from wall-clock seconds,
    // so re-evaluating it after the request can flake at a second boundary.
    final fresh = freshJwt;
    final fake = FakeAdapter((o) {
      if (o.path == '/auth/refresh') {
        return (200, {'accessToken': fresh, 'refreshToken': 'r2'});
      }
      return (200, {'ok': true});
    });
    final dio = createDio(store, adapter: fake);

    final res = await dio.get<Map>('/customer/me');
    expect(res.data!['ok'], true);
    expect(fake.hits.first, '/auth/refresh'); // refresh happened first
    expect(store.get()!.accessToken, fresh);
    expect(store.get()!.refreshToken, 'r2');
  });

  test('reactively refreshes on a 401 and retries once', () async {
    final store = await storeWith(freshJwt, 'r1');
    var meCalls = 0;
    final fake = FakeAdapter((o) {
      if (o.path == '/auth/refresh') {
        return (200, {'accessToken': freshJwt, 'refreshToken': 'r2'});
      }
      meCalls++;
      return meCalls == 1
          ? (401, {'message': 'Unauthorized'})
          : (200, {'ok': true});
    });
    final dio = createDio(store, adapter: fake);

    final res = await dio.get<Map>('/customer/me');
    expect(res.data!['ok'], true);
    expect(store.get()!.refreshToken, 'r2');
  });

  test('retries a GET once after a free-tier cold-start 503', () async {
    final store = await storeWith(freshJwt, 'r1');
    var calls = 0;
    final fake = FakeAdapter((o) {
      calls++;
      return calls == 1
          ? (503, {'message': 'Service Unavailable'})
          : (200, {'ok': true});
    });
    final dio = createDio(store, adapter: fake);

    final res = await dio.get<Map>('/customer/me');
    expect(res.data!['ok'], true);
    expect(calls, 2); // one cold-start blip, then success
  });

  test('maps a 429 to a friendly free-limit message', () async {
    final store = await storeWith(freshJwt, 'r1');
    final fake = FakeAdapter((o) => (429, {'message': 'Too Many Requests'}));
    final dio = createDio(store, adapter: fake);

    await expectLater(
      dio.get('/customer/me'),
      throwsA(
        isA<DioException>().having(
          (e) => (e.error as ApiError).message,
          'message',
          'Daily free limit reached. Please try again later.',
        ),
      ),
    );
  });

  test('business 401 (check-in OTP) does NOT refresh', () async {
    final store = await storeWith(freshJwt, 'r1');
    final fake = FakeAdapter((o) => (401, {'message': 'Invalid check-in OTP'}));
    final dio = createDio(store, adapter: fake);

    await expectLater(
      dio.post('/caregiver/visits/1/check-in'),
      throwsApiError(401),
    );
    expect(fake.hits.contains('/auth/refresh'), isFalse);
  });

  test('5xx on refresh keeps the session and throws networkError', () async {
    final store = await storeWith(expiredJwt, 'r1');
    final fake = FakeAdapter((o) {
      if (o.path == '/auth/refresh') return (503, {'message': 'down'});
      return (401, {'message': 'Unauthorized'});
    });
    final dio = createDio(store, adapter: fake);

    await expectLater(dio.get('/customer/me'), throwsApiError(0));
    expect(store.get(), isNotNull); // session preserved
  });

  test('401 on refresh clears the session', () async {
    final store = await storeWith(expiredJwt, 'r1');
    final fake = FakeAdapter((o) {
      if (o.path == '/auth/refresh') return (401, {'message': 'bad refresh'});
      return (401, {'message': 'Unauthorized'});
    });
    final dio = createDio(store, adapter: fake);

    await expectLater(dio.get('/customer/me'), throwsA(isA<DioException>()));
    expect(store.get(), isNull); // session cleared
  });

  test('concurrent expired requests share a single refresh', () async {
    final store = await storeWith(expiredJwt, 'r1');
    final fake = FakeAdapter((o) {
      if (o.path == '/auth/refresh') {
        return (200, {'accessToken': freshJwt, 'refreshToken': 'r2'});
      }
      return (200, {'ok': true});
    });
    final dio = createDio(store, adapter: fake);

    await Future.wait([dio.get('/customer/me'), dio.get('/customer/me')]);
    final refreshes = fake.hits.where((h) => h == '/auth/refresh').length;
    expect(refreshes, 1);
  });
}
