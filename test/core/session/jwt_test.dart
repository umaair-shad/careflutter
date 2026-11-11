import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/session/jwt.dart';

String _seg(Map<String, dynamic> m) =>
    base64Url.encode(utf8.encode(json.encode(m))).replaceAll('=', '');

String makeJwt(Map<String, dynamic> payload) =>
    '${_seg({'alg': 'HS256'})}.${_seg(payload)}.sig';

void main() {
  test('decodeToken reads the role claim', () {
    final t = makeJwt({'sub': 'u1', 'role': 'CAREGIVER', 'exp': 9999999999});
    expect(decodeToken(t)!['role'], 'CAREGIVER');
  });

  test('decodeToken returns null for garbage', () {
    expect(decodeToken('not-a-jwt'), isNull);
  });

  test('isTokenExpired: past exp is expired', () {
    final past = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 100;
    expect(isTokenExpired(makeJwt({'exp': past})), isTrue);
  });

  test('isTokenExpired: 10 minutes out is not expired (30s skew)', () {
    final future = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 600;
    expect(isTokenExpired(makeJwt({'exp': future}), skewSeconds: 30), isFalse);
  });

  test('isTokenExpired: within the skew window is expired', () {
    final soon = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 10;
    expect(isTokenExpired(makeJwt({'exp': soon}), skewSeconds: 30), isTrue);
  });

  test('isTokenExpired: null token is expired', () {
    expect(isTokenExpired(null), isTrue);
  });
}
