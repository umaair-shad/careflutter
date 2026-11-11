import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/config/env.dart';

void main() {
  test('apiBaseUrl is a versioned /api/v1 URL', () {
    expect(Env.apiBaseUrl, contains('/api/v1'));
  });

  test('apiBaseUrl falls back to the ngrok dev tunnel in debug/test', () {
    // No --dart-define is set under `flutter test`, and kReleaseMode is false,
    // so the debug default (the ngrok tunnel) is used.
    expect(
      Env.apiBaseUrl,
      'https://reoccupy-dodge-dexterity.ngrok-free.dev/api/v1',
    );
  });

  test('isRelease is false under the test runner', () {
    expect(Env.isRelease, isFalse);
  });
}
