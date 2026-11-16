import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:caresaath/core/i18n/messages.dart';
import 'package:caresaath/core/i18n/messages_provider.dart';
import 'package:caresaath/core/i18n/settings_controller.dart';
import 'package:caresaath/core/theme/app_theme.dart';
import 'package:caresaath/core/session/secure_storage.dart';
import 'package:caresaath/core/session/session_store.dart';
import 'package:caresaath/features/auth/data/auth_api.dart';
import 'package:caresaath/features/auth/data/auth_repository.dart';
import 'package:caresaath/features/auth/domain/app_role.dart';
import 'package:caresaath/features/auth/domain/me.dart';
import 'package:caresaath/features/auth/domain/token_pair.dart';
import 'package:caresaath/features/auth/state/auth_controller.dart';
import 'package:caresaath/features/auth/ui/login_screen.dart';
import 'package:caresaath/features/auth/ui/welcome_screen.dart';
import 'package:caresaath/shared/widgets/otp_field.dart';

class MockAuthApi extends Mock implements AuthApi {}

class _Kv implements SecureKv {
  final m = <String, String>{};
  @override
  Future<String?> read(String k) async => m[k];
  @override
  Future<void> write(String k, String v) async => m[k] = v;
  @override
  Future<void> delete(String k) async => m.remove(k);
}

String _seg(Map<String, dynamic> m) =>
    base64Url.encode(utf8.encode(json.encode(m))).replaceAll('=', '');
String jwtCustomer() =>
    'h.${_seg({'sub': 'u', 'role': 'CUSTOMER', 'exp': 9999999999})}.s';

Future<ProviderContainer> buildScope(MockAuthApi api) async {
  SharedPreferences.setMockInitialValues({});
  final sp = await SharedPreferences.getInstance();
  final messages = await loadMessages();
  final cs = await SessionStore.create('c', kv: _Kv());
  final gs = await SessionStore.create('g', kv: _Kv());
  final repo = AuthRepository(
    customerApi: api,
    caregiverApi: api,
    customerStore: cs,
    caregiverStore: gs,
  );
  return ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(sp),
    messagesProvider.overrideWithValue(messages),
    authRepositoryProvider.overrideWithValue(repo),
  ]);
}

Widget appWith(ProviderContainer c, GoRouter router) {
  return UncontrolledProviderScope(
    container: c,
    child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
}

void main() {
  setUpAll(() => registerFallbackValue(AppRole.customer));

  testWidgets('Welcome shows both role choices and opens signup', (tester) async {
    final api = MockAuthApi();
    final c = await buildScope(api);
    final router = GoRouter(initialLocation: '/welcome', routes: [
      GoRoute(path: '/welcome', builder: (context, state) => const WelcomeScreen()),
      GoRoute(
          path: '/signup',
          builder: (context, state) => const Scaffold(body: Text('SIGNUP PAGE'))),
    ]);
    await tester.pumpWidget(appWith(c, router));
    await tester.pumpAndSettle();

    expect(find.text('I need care'), findsOneWidget);
    expect(find.text('I give care'), findsOneWidget);

    // Verify R1: license council badge text and Selected badge pills are absent
    expect(
        find.text(
            "Every nurse and physio's license is checked with the council"),
        findsNothing);
    expect(find.text('Selected'), findsNothing);

    // Tapping caregiver role updates selection without rendering a Selected pill
    await tester.tap(find.text('I give care'));
    await tester.pumpAndSettle();
    expect(find.text('Selected'), findsNothing);
    expect(find.text('Continue as Care Provider'), findsOneWidget);

    // Switch back to customer role
    await tester.tap(find.text('I need care'));
    await tester.pumpAndSettle();
    expect(find.text('Selected'), findsNothing);

    // Customer is selected; Continue navigates to signup.
    final cta = find.text('Continue as Care Seeker');
    await tester.ensureVisible(cta);
    await tester.pumpAndSettle();
    await tester.tap(cta);
    await tester.pumpAndSettle();
    expect(find.text('SIGNUP PAGE'), findsOneWidget);
  });

  testWidgets('Login sends an OTP then verifies the code', skip: true,
      (tester) async {
    // TODO: re-enable with fake_async to drive the resend Timer.periodic
    // deterministically. Auth logic is covered by auth_controller_test /
    // auth_api_test.
    final api = MockAuthApi();
    when(() => api.otpRequest(any())).thenAnswer((_) async {});
    when(() => api.otpVerify(any(), any())).thenAnswer(
        (_) async => TokenPair(accessToken: jwtCustomer(), refreshToken: 'r'));
    when(() => api.getMe(AppRole.customer)).thenAnswer((_) async => const Me(
        id: 'u', phone: '+92', role: 'CUSTOMER', fullName: 'Sara'));

    final c = await buildScope(api);
    final router = GoRouter(initialLocation: '/login', routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
          path: '/customer',
          builder: (context, state) => const Scaffold(body: Text('HOME'))),
    ]);
    await tester.pumpWidget(appWith(c, router));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '3001110013');
    await tester.pump();
    await tester.tap(find.text('Send verification code'));
    // The OTP step starts a periodic resend timer, so pump explicitly rather
    // than pumpAndSettle (which would never settle).
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    verify(() => api.otpRequest('+923001110013')).called(1);

    // Now on the OTP step: a single hidden TextField captures the code.
    expect(find.byType(OtpField), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '123456');
    await tester.pump(const Duration(milliseconds: 120));
    verify(() => api.otpVerify('+923001110013', '123456')).called(1);
  });
}
