import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:caresaath/core/i18n/settings_controller.dart' show sharedPreferencesProvider;
import 'package:caresaath/core/network/api_error.dart';
import 'package:caresaath/core/session/jwt.dart';
import 'package:caresaath/core/session/secure_storage.dart';
import 'package:caresaath/core/session/session_store.dart';
import 'package:caresaath/features/auth/data/auth_api.dart';
import 'package:caresaath/features/auth/data/auth_repository.dart';
import 'package:caresaath/features/auth/domain/app_role.dart';
import 'package:caresaath/features/auth/domain/caregiver_stage.dart';
import 'package:caresaath/features/auth/domain/me.dart';
import 'package:caresaath/features/auth/domain/token_pair.dart';
import 'package:caresaath/features/auth/state/auth_controller.dart';

class MockAuthApi extends Mock implements AuthApi {}

class _Kv implements SecureKv {
  final Map<String, String> m = {};
  @override
  Future<String?> read(String k) async => m[k];
  @override
  Future<void> write(String k, String v) async => m[k] = v;
  @override
  Future<void> delete(String k) async => m.remove(k);
}

String _seg(Map<String, dynamic> m) =>
    base64Url.encode(utf8.encode(json.encode(m))).replaceAll('=', '');
String jwtRole(String role) => 'h.${_seg({'sub': 'u', 'role': role, 'exp': 9999999999})}.s';

Me meRole(String role, {String? verification}) => Me(
      id: 'u1',
      phone: '+92',
      role: role,
      fullName: 'Test',
      caregiverProfile: verification == null
          ? null
          : CaregiverProfileRef(id: 'cp', verificationStatus: verification),
    );

class Harness {
  late final MockAuthApi customerApi;
  late final MockAuthApi caregiverApi;
  late final SessionStore customerStore;
  late final SessionStore caregiverStore;
  late final ProviderContainer container;

  Future<void> setup({Map<String, Object> prefs = const {}}) async {
    customerApi = MockAuthApi();
    caregiverApi = MockAuthApi();
    customerStore = await SessionStore.create('c', kv: _Kv());
    caregiverStore = await SessionStore.create('g', kv: _Kv());
    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    final repo = AuthRepository(
      customerApi: customerApi,
      caregiverApi: caregiverApi,
      customerStore: customerStore,
      caregiverStore: caregiverStore,
    );
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(repo),
      sharedPreferencesProvider.overrideWithValue(sp),
      adminBlockedMessageProvider.overrideWithValue('ADMIN_MSG'),
    ]);
  }

  AuthController get ctrl => container.read(authControllerProvider.notifier);
  AuthState get state => container.read(authControllerProvider);
}

void main() {
  setUpAll(() {
    registerFallbackValue(AppRole.customer);
  });

  test('admin sign-in is blocked with a message and does not sign in', () async {
    final h = Harness();
    await h.setup();
    when(() => h.customerApi.otpVerify(any(), any())).thenAnswer(
        (_) async => TokenPair(accessToken: jwtRole('ADMIN'), refreshToken: 'r'));
    when(() => h.customerApi.logout(any())).thenAnswer((_) async {});

    final msg = await h.ctrl.signIn('+92', '123456');
    expect(msg, 'ADMIN_MSG');
    expect(h.state.role, isNull);
    verify(() => h.customerApi.logout('r')).called(1);
  });

  test('customer number with caregiver intent routes to caregiver', () async {
    final h = Harness();
    await h.setup();
    when(() => h.customerApi.otpVerify(any(), any())).thenAnswer((_) async =>
        TokenPair(accessToken: jwtRole('CUSTOMER'), refreshToken: 'r'));
    when(() => h.caregiverApi.getMe(AppRole.caregiver))
        .thenAnswer((_) async => meRole('CAREGIVER', verification: 'APPROVED'));

    final msg = await h.ctrl.signIn('+92', '123456', intent: AppRole.caregiver);
    expect(msg, isNull);
    expect(h.state.role, AppRole.caregiver);
    expect(h.state.caregiverStage, CaregiverStage.approved);
    expect(h.caregiverStore.get(), isNotNull);
  });

  test('boot offline keeps the session and sets bootError', () async {
    final h = Harness();
    await h.setup(prefs: {'caresaath.app.role': 'customer'});
    await h.customerStore
        .set(const Session(accessToken: 'a', refreshToken: 'r', phone: '+92'));
    when(() => h.customerApi.getMe(AppRole.customer))
        .thenThrow(networkError); // ApiError(0)

    await h.ctrl.boot();
    expect(h.state.bootError, isNotNull);
    expect(h.customerStore.get(), isNotNull); // session preserved
  });

  test('boot retries a transient /me failure without flashing an error', () async {
    final h = Harness();
    await h.setup(prefs: {'caresaath.app.role': 'customer'});
    await h.customerStore
        .set(const Session(accessToken: 'a', refreshToken: 'r', phone: '+92'));
    var attempt = 0;
    when(() => h.customerApi.getMe(AppRole.customer)).thenAnswer((_) async {
      attempt++;
      if (attempt == 1) throw networkError;
      return meRole('CUSTOMER');
    });

    await h.ctrl.boot();
    expect(h.state.bootError, isNull);
    expect(h.state.role, AppRole.customer);
    expect(h.customerStore.get(), isNotNull);
  });

  test('boot with 401 clears sessions and drops to signed-out', () async {
    final h = Harness();
    await h.setup(prefs: {'caresaath.app.role': 'customer'});
    await h.customerStore
        .set(const Session(accessToken: 'a', refreshToken: 'r', phone: '+92'));
    when(() => h.customerApi.getMe(AppRole.customer))
        .thenThrow(const ApiError(401, 'Unauthorized'));

    await h.ctrl.boot();
    expect(h.state.role, isNull);
    expect(h.state.bootError, isNull);
    expect(h.customerStore.get(), isNull);
  });

  test('reloadMe repairs the caregiver role only once, never in a loop', () async {
    final h = Harness();
    await h.setup();
    when(() => h.customerApi.otpVerify(any(), any())).thenAnswer((_) async =>
        TokenPair(accessToken: jwtRole('CUSTOMER'), refreshToken: 'r'));
    when(() => h.caregiverApi.getMe(AppRole.caregiver))
        .thenAnswer((_) async => meRole('CAREGIVER', verification: 'APPROVED'));
    when(() => h.customerApi.refresh(any())).thenAnswer((_) async =>
        TokenPair(accessToken: jwtRole('CAREGIVER'), refreshToken: 'r2'));

    await h.ctrl.signIn('+92', '123456', intent: AppRole.caregiver);

    // Right after caregiver registration the JWT still says CUSTOMER, so one
    // repair is expected.
    await h.ctrl.reloadMe();
    expect(decodeToken(h.caregiverStore.get()!.accessToken)?['role'],
        'CAREGIVER');

    // Once the claim says CAREGIVER, repeated /me reads (socket ready, resume,
    // foreground push) must NOT rotate the refresh token again — that was the
    // loop which wiped the session and looked like a spontaneous logout.
    await h.ctrl.reloadMe();
    await h.ctrl.reloadMe();
    verify(() => h.customerApi.refresh(any())).called(1);
  });

  test('signOut clears both stores', () async {
    final h = Harness();
    await h.setup();
    when(() => h.customerApi.otpVerify(any(), any())).thenAnswer((_) async =>
        TokenPair(accessToken: jwtRole('CUSTOMER'), refreshToken: 'r'));
    when(() => h.customerApi.getMe(AppRole.customer))
        .thenAnswer((_) async => meRole('CUSTOMER'));
    when(() => h.customerApi.logout(any())).thenAnswer((_) async {});
    await h.ctrl.signIn('+92', '123456');
    expect(h.state.role, AppRole.customer);

    await h.ctrl.signOut();
    expect(h.state.role, isNull);
    expect(h.customerStore.get(), isNull);
    expect(h.caregiverStore.get(), isNull);
  });
}
