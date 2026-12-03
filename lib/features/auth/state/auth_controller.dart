import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/i18n/settings_controller.dart'
    show settingsProvider, sharedPreferencesProvider;
import '../../../core/network/api_error.dart';
import '../../../core/push/push_unregister.dart';
import '../../../core/session/jwt.dart';
import '../../../core/session/session_store.dart';
import '../data/auth_repository.dart';
import '../domain/app_role.dart';
import '../domain/caregiver_stage.dart';
import '../domain/me.dart';

const _roleKey = 'caresaath.app.role';
const _lastRoleKey = 'caresaath.app.lastRole';

/// Repository of auth APIs + session stores (override in `main` and tests).
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => throw UnimplementedError('override authRepositoryProvider'),
);

/// Message shown when an ADMIN tries to sign in (admins use the web console).
/// The app overrides this with a translated string.
final adminBlockedMessageProvider =
    Provider<String>((ref) => 'Admins use the web console.');

@immutable
class AuthState {
  const AuthState({
    this.booting = true,
    this.bootError,
    this.role,
    this.me,
    this.signInEpoch = 0,
  });

  final bool booting;
  final Object? bootError;
  final AppRole? role;
  final Me? me;

  /// Increments only on a real sign-in/sign-up (never on session restore).
  /// Post-login one-time setup (notification + live-location permission) listens
  /// to this, so the OS prompts can never appear on splash/welcome.
  final int signInEpoch;

  CaregiverStage? get caregiverStage =>
      role == AppRole.caregiver && me != null ? me!.caregiverStage : null;

  AuthState copyWith({
    bool? booting,
    Object? bootError,
    AppRole? role,
    Me? me,
    int? signInEpoch,
    bool clearError = false,
    bool clearSession = false,
  }) =>
      AuthState(
        booting: booting ?? this.booting,
        bootError: clearError ? null : (bootError ?? this.bootError),
        role: clearSession ? null : (role ?? this.role),
        me: clearSession ? null : (me ?? this.me),
        signInEpoch: signInEpoch ?? this.signInEpoch,
      );
}

/// Auth state machine, ported from `carenative/src/auth/AuthContext.tsx`.
class AuthController extends Notifier<AuthState> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AuthState build() => const AuthState(booting: true);

  void _clearAll() {
    _repo.customerStore.clear();
    _repo.caregiverStore.clear();
    _prefs.remove(_roleKey);
  }

  /// Restore the last session on launch. A cold-start /me can fail once while
  /// the API wakes up, so retry transparently while the branded loader is still
  /// up — the splash must never flash an offline card for a valid session.
  /// Only a 401/403 ends the session; a repeated offline/5xx keeps it and shows
  /// a retry card.
  Future<void> boot() async {
    state = state.copyWith(booting: true, clearError: true);
    final saved = _prefs.getString(_roleKey);
    try {
      await _restoreSession(saved);
    } on ApiError catch (e) {
      if (_isUnauthorized(e)) {
        _clearAll();
        state = const AuthState(booting: false);
        return;
      }
      // Transient first failure: retry once without leaving the splash loader.
      try {
        await _restoreSession(saved);
      } on ApiError catch (retryError) {
        if (_isUnauthorized(retryError)) {
          _clearAll();
          state = const AuthState(booting: false);
        } else {
          state = AuthState(booting: false, bootError: retryError);
        }
      } catch (_) {
        state = AuthState(booting: false, bootError: e);
      }
    } catch (_) {
      // Non-API failure (decode/socket) — give it one more quiet attempt.
      try {
        await _restoreSession(saved);
      } catch (_) {
        state = AuthState(booting: false, bootError: networkError);
      }
    }
  }

  Future<void> _restoreSession(String? saved) async {
    if (saved == 'customer' && _repo.customerStore.get() != null) {
      final me = await _repo.customerApi.getMe(AppRole.customer);
      await ref
          .read(settingsProvider.notifier)
          .syncFromServerLanguage(me.preferredLanguage);
      state = AuthState(booting: false, role: AppRole.customer, me: me);
    } else if (saved == 'caregiver' && _repo.caregiverStore.get() != null) {
      final me = await _repo.caregiverApi.getMe(AppRole.caregiver);
      await ref
          .read(settingsProvider.notifier)
          .syncFromServerLanguage(me.preferredLanguage);
      state = AuthState(booting: false, role: AppRole.caregiver, me: me);
    } else {
      state = const AuthState(booting: false);
    }
  }

  static bool _isUnauthorized(ApiError e) =>
      e.status == 401 || e.status == 403;

  void retryBoot() {
    boot();
  }

  /// Verify the login OTP and open the app for the number's role. Returns an
  /// error message to show, or null on success. Hard errors (network) throw.
  Future<String?> signIn(String phone, String code, {AppRole? intent}) async {
    final tokens = await _repo.authApi.otpVerify(phone, code);
    final claimed = decodeToken(tokens.accessToken)?['role'];
    if (claimed == 'ADMIN') {
      // Admins use the web console: revoke and stay signed out.
      await _repo.authApi.logout(tokens.refreshToken).catchError((_) {});
      return ref.read(adminBlockedMessageProvider);
    }
    final role = (claimed == 'CAREGIVER' || intent == AppRole.caregiver)
        ? AppRole.caregiver
        : AppRole.customer;
    await _finishSignIn(role, phone, tokens.accessToken, tokens.refreshToken);
    return null;
  }

  /// Complete a new account: verify the signup OTP and open the chosen role.
  Future<String?> signUp(String phone, String code, AppRole role) async {
    final tokens = await _repo.authApi.signupVerify(phone, code);
    await _finishSignIn(role, phone, tokens.accessToken, tokens.refreshToken);
    return null;
  }

  Future<void> _finishSignIn(
      AppRole role, String phone, String access, String refresh) async {
    await _repo
        .storeFor(role)
        .set(Session(accessToken: access, refreshToken: refresh, phone: phone));
    final me = await _repo.apiFor(role).getMe(role);
    await ref
        .read(settingsProvider.notifier)
        .syncFromServerLanguage(me.preferredLanguage);
    await _prefs.setString(_roleKey, role.name);
    await _prefs.setString(_lastRoleKey, role.name);
    // Bump the epoch last: post-login permission wiring sees a fully signed-in
    // state (role + me + tokens) when it reacts.
    state = AuthState(
      booting: false,
      role: role,
      me: me,
      signInEpoch: state.signInEpoch + 1,
    );
  }

  Future<void> signOut() async {
    final role = state.role;
    final refresh = role != null ? _repo.storeFor(role).get()?.refreshToken : null;
    // Drop the FCM token while the session is still valid, otherwise the
    // unregister call has no bearer token and the device stays registered.
    if (role != null) {
      await ref.read(pushUnregisterProvider)(role).catchError((_) {});
    }
    _clearAll();
    state = const AuthState(booting: false);
    if (role != null && refresh != null) {
      await _repo.apiFor(role).logout(refresh).catchError((_) {});
    }
  }

  /// Re-read /me (after registering, or to check verification status).
  Future<void>? _roleRepair;

  Future<void> reloadMe() async {
    final role = state.role;
    if (role == null) return;
    if (role == AppRole.caregiver) {
      final s = _repo.caregiverStore.get();
      if (s != null) {
        final claim = decodeToken(s.accessToken)?['role']?.toString().toUpperCase();
        // Only repair the token once, right after /caregiver/register, when it
        // still carries the CUSTOMER role. Rotating on EVERY /me read created a
        // loop: socket ready -> reloadMe -> refresh -> token write -> hard
        // reconnect -> ready -> ... The backend only tolerates refresh-token
        // reuse for 30s, so the loop eventually wiped the session ("logout").
        if (claim != null && claim != 'CAREGIVER') {
          await (_roleRepair ??= _repairCaregiverRole(s)
              .whenComplete(() => _roleRepair = null));
        }
      }
    }
    final me = await _repo.apiFor(role).getMe(role);
    await ref
        .read(settingsProvider.notifier)
        .syncFromServerLanguage(me.preferredLanguage);
    state = state.copyWith(me: me);
  }

  Future<void> _repairCaregiverRole(Session s) async {
    try {
      final t = await _repo.authApi.refresh(s.refreshToken);
      await _repo.caregiverStore.set(
        s.copyWith(accessToken: t.accessToken, refreshToken: t.refreshToken),
      );
    } catch (_) {/* getMe below surfaces any real failure */}
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
