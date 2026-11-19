import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:caresaath/core/i18n/messages.dart';
import 'package:caresaath/core/i18n/messages_provider.dart';
import 'package:caresaath/core/i18n/settings_controller.dart';
import 'package:caresaath/core/security/app_lock_controller.dart';
import 'package:caresaath/core/security/app_lock_gate.dart';
import 'package:caresaath/core/security/biometric_service.dart';
import 'package:caresaath/core/theme/app_theme.dart';
import 'package:caresaath/features/auth/domain/app_role.dart';
import 'package:caresaath/features/auth/state/auth_controller.dart';
import 'package:caresaath/features/auth/state/auth_state.dart';

class MockBiometricService extends Mock implements BiometricService {}

class FakeAuthController extends Notifier<AuthState> implements AuthController {
  FakeAuthController(this._initial);
  final AuthState _initial;

  @override
  AuthState build() => _initial;

  @override
  Future<void> boot() async {}

  @override
  Future<bool> sendOtp(String phone) async => true;

  @override
  Future<bool> verifyOtp(String phone, String code, {String? fullName, String? email}) async => true;

  @override
  Future<void> signOut() async {
    state = state.copyWith(clearRole: true);
  }

  @override
  void setRole(AppRole role) {
    state = state.copyWith(role: role);
  }

  @override
  void updateName(String name) {}

  @override
  void updateEmail(String email) {}

  @override
  void updatePhone(String phone) {}

  @override
  void updateAvatarUrl(String? url) {}
}

void main() {
  late MockBiometricService mockBiometric;
  late SharedPreferences prefs;
  late Map<String, MessageTree> messages;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    messages = await loadMessages();
  });

  setUp(() {
    mockBiometric = MockBiometricService();
    when(() => mockBiometric.isDeviceSupported()).thenAnswer((_) async => true);
    when(() => mockBiometric.canCheckBiometrics()).thenAnswer((_) async => true);
    when(() => mockBiometric.getAvailableBiometrics())
        .thenAnswer((_) async => [BiometricType.fingerprint]);
    when(() => mockBiometric.authenticate(
          localizedReason: any(named: 'localizedReason'),
          biometricOnly: any(named: 'biometricOnly'),
        )).thenAnswer((_) async => true);
  });

  test('AppLockNotifier initializes from SharedPreferences and hardware check', () async {
    await prefs.setBool(kAppLockEnabledKey, false);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        biometricServiceProvider.overrideWithValue(mockBiometric),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(appLockProvider).isEnabled, false);
    expect(container.read(appLockProvider).isLocked, false);

    // Wait for microtask _initHardwareSupport
    await pumpEventQueue();

    expect(container.read(appLockProvider).isSupported, true);
    expect(container.read(appLockProvider).hasFingerprint, true);
  });

  test('AppLockNotifier toggles enabled when authenticate succeeds', () async {
    await prefs.setBool(kAppLockEnabledKey, false);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        biometricServiceProvider.overrideWithValue(mockBiometric),
      ],
    );
    addTearDown(container.dispose);

    final ok = await container
        .read(appLockProvider.notifier)
        .setEnabled(true, localizedReason: 'Test enable');

    expect(ok, true);
    expect(container.read(appLockProvider).isEnabled, true);
    expect(prefs.getBool(kAppLockEnabledKey), true);
  });

  test('AppLockNotifier does not toggle if authenticate fails', () async {
    await prefs.setBool(kAppLockEnabledKey, false);
    when(() => mockBiometric.authenticate(
          localizedReason: any(named: 'localizedReason'),
          biometricOnly: any(named: 'biometricOnly'),
        )).thenAnswer((_) async => false);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        biometricServiceProvider.overrideWithValue(mockBiometric),
      ],
    );
    addTearDown(container.dispose);

    final ok = await container
        .read(appLockProvider.notifier)
        .setEnabled(true, localizedReason: 'Test enable');

    expect(ok, false);
    expect(container.read(appLockProvider).isEnabled, false);
    expect(prefs.getBool(kAppLockEnabledKey), false);
  });

  testWidgets('AppLockGate shows locked UI and unlocks on authentication',
      (tester) async {
    await prefs.setBool(kAppLockEnabledKey, true);
    when(() => mockBiometric.authenticate(
          localizedReason: any(named: 'localizedReason'),
          biometricOnly: any(named: 'biometricOnly'),
        )).thenAnswer((_) async => false); // initial auto-prompt fails/cancelled

    final signedInAuth = AuthState.initial().copyWith(
      role: AppRole.customer,
      booting: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          biometricServiceProvider.overrideWithValue(mockBiometric),
          messagesProvider.overrideWithValue(messages),
          authControllerProvider.overrideWith(() => FakeAuthController(signedInAuth)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const AppLockGate(
            child: Text('Secret CareSaath Content'),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify app lock UI is showing and content is hidden
    expect(find.text('Secret CareSaath Content'), findsNothing);
    expect(find.text('CareSaath is locked'), findsOneWidget);
    expect(find.text('Unlock CareSaath'), findsOneWidget);

    // Now user taps Unlock button and auth succeeds
    when(() => mockBiometric.authenticate(
          localizedReason: any(named: 'localizedReason'),
          biometricOnly: any(named: 'biometricOnly'),
        )).thenAnswer((_) async => true);

    await tester.tap(find.text('Unlock CareSaath'));
    await tester.pumpAndSettle();

    // Content is now revealed
    expect(find.text('Secret CareSaath Content'), findsOneWidget);
    expect(find.text('CareSaath is locked'), findsNothing);
  });
}
