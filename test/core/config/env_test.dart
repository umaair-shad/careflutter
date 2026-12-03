import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/config/env.dart';

void main() {
  test('apiBaseUrl is a versioned /api/v1 URL', () {
    expect(Env.apiBaseUrl, contains('/api/v1'));
  });

  test('apiBaseUrl falls back to the Render deployment without a define', () {
    // No --dart-define is set under `flutter test`, so the compile-time default
    // is used. Debug and release now share one default: point a build at a
    // a different backend with --dart-define=API_BASE_URL=http://…/api/v1.
    expect(
      Env.apiBaseUrl,
      'https://caresaath-api.onrender.com/api/v1',
    );
  });

  test('isRelease is false under the test runner', () {
    expect(Env.isRelease, isFalse);
  });

  test('apiAccessKey defaults to empty when no --dart-define is provided', () {
    expect(Env.apiAccessKey, isEmpty);
  });
}
