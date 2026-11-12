import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/features/auth/data/auth_api.dart';
import 'package:caresaath/features/auth/domain/app_role.dart';

class RecordingAdapter implements HttpClientAdapter {
  RecordingAdapter(this.handler);
  final (int, Object?) Function(RequestOptions o) handler;
  final List<({String method, String path, Object? body})> calls = [];

  @override
  Future<ResponseBody> fetch(
      RequestOptions options, Stream<Uint8List>? rs, Future<void>? c) async {
    calls.add((method: options.method, path: options.path, body: options.data));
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

AuthApi apiWith(RecordingAdapter a) {
  final dio = Dio(BaseOptions(baseUrl: 'https://x/api/v1'));
  dio.httpClientAdapter = a;
  return AuthApi(dio);
}

void main() {
  test('otpVerify POSTs /auth/otp/verify and returns a TokenPair', () async {
    final a = RecordingAdapter(
        (o) => (200, {'accessToken': 'acc', 'refreshToken': 'ref'}));
    final api = apiWith(a);

    final tokens = await api.otpVerify('+92300', '123456');
    expect(tokens.accessToken, 'acc');
    expect(tokens.refreshToken, 'ref');
    expect(a.calls.single.method, 'POST');
    expect(a.calls.single.path, '/auth/otp/verify');
    expect((a.calls.single.body as Map)['phone'], '+92300');
    expect((a.calls.single.body as Map)['code'], '123456');
  });

  test('getMe(caregiver) GETs /customer/me (works for any role)', () async {
    final a = RecordingAdapter((o) => (
          200,
          {'id': 'c1', 'phone': '+92', 'role': 'CAREGIVER', 'fullName': 'Ali'}
        ));
    final api = apiWith(a);

    final me = await api.getMe(AppRole.caregiver);
    expect(me.role, 'CAREGIVER');
    expect(a.calls.single.method, 'GET');
    expect(a.calls.single.path, '/customer/me');
  });

  test('signup POSTs /auth/signup with role', () async {
    final a = RecordingAdapter((o) => (201, null));
    final api = apiWith(a);
    await api.signup(phone: '+92', fullName: 'Sara', role: AppRole.customer);
    expect(a.calls.single.path, '/auth/signup');
    expect((a.calls.single.body as Map)['role'], 'CUSTOMER');
  });
}
