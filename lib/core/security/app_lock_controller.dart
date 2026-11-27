import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../i18n/settings_controller.dart' show sharedPreferencesProvider;
import 'biometric_service.dart';

const kAppLockEnabledKey = 'caresaath.security.app_lock_enabled';

/// Auto-lock timeout when switching out of CareSaath to another app.
/// A short grace period (15s) avoids locking if the user quickly toggles a
/// system permission or pulls down quick settings.
const Duration kAppLockGracePeriod = Duration(seconds: 15);

@immutable
class AppLockState {
  const AppLockState({
    required this.isSupported,
    required this.isEnabled,
    required this.isLocked,
    required this.isAuthenticating,
    this.availableTypes = const [],
  });

  final bool isSupported;
  final bool isEnabled;
  final bool isLocked;
  final bool isAuthenticating;
  final List<BiometricType> availableTypes;

  bool get hasFingerprint =>
      availableTypes.contains(BiometricType.fingerprint) ||
      availableTypes.contains(BiometricType.strong);

  bool get hasFace =>
      availableTypes.contains(BiometricType.face);

  AppLockState copyWith({
    bool? isSupported,
    bool? isEnabled,
    bool? isLocked,
    bool? isAuthenticating,
    List<BiometricType>? availableTypes,
  }) {
    return AppLockState(
      isSupported: isSupported ?? this.isSupported,
      isEnabled: isEnabled ?? this.isEnabled,
      isLocked: isLocked ?? this.isLocked,
      isAuthenticating: isAuthenticating ?? this.isAuthenticating,
      availableTypes: availableTypes ?? this.availableTypes,
    );
  }
}

class AppLockNotifier extends Notifier<AppLockState> {
  BiometricService get _service => ref.read(biometricServiceProvider);
  DateTime? _pausedAt;

  @override
  AppLockState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final enabled = prefs.getBool(kAppLockEnabledKey) ?? false;

    // Trigger hardware capability checks asynchronously.
    Future.microtask(_initHardwareSupport);

    return AppLockState(
      isSupported: false,
      isEnabled: enabled,
      isLocked: enabled,
      isAuthenticating: false,
    );
  }

  Future<void> _initHardwareSupport() async {
    final supported = await _service.isDeviceSupported();
    final types = await _service.getAvailableBiometrics();
    if (!ref.mounted) return; // provider was disposed while native checks ran
    state = state.copyWith(
      isSupported: supported,
      availableTypes: types,
    );
  }

  /// Called when the app enters background or is paused.
  void recordPaused() {
    _pausedAt = DateTime.now();
  }

  /// Called when the app resumes. Relocks if the grace period has elapsed.
  void handleResumed({required bool hasActiveSession}) {
    if (!state.isEnabled || !hasActiveSession) return;

    final pausedAt = _pausedAt;
    _pausedAt = null;

    if (pausedAt != null &&
        DateTime.now().difference(pausedAt) > kAppLockGracePeriod) {
      state = state.copyWith(isLocked: true);
    }
  }

  /// Toggles App Lock in Settings. Requires user authentication before
  /// altering the setting to prevent unauthorized toggles.
  Future<bool> setEnabled(bool enable, {required String localizedReason}) async {
    if (state.isAuthenticating) return false;

    state = state.copyWith(isAuthenticating: true);
    try {
      final success = await _service.authenticate(localizedReason: localizedReason);
      if (!success) return false;

      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setBool(kAppLockEnabledKey, enable);

      state = state.copyWith(
        isEnabled: enable,
        isLocked: false,
      );
      return true;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  /// Attempts to unlock the app with the native biometric / screen lock prompt.
  Future<bool> unlock({required String localizedReason}) async {
    if (!state.isLocked) return true;
    if (state.isAuthenticating) return false;

    state = state.copyWith(isAuthenticating: true);
    try {
      final success = await _service.authenticate(localizedReason: localizedReason);
      if (success) {
        state = state.copyWith(isLocked: false);
      }
      return success;
    } finally {
      state = state.copyWith(isAuthenticating: false);
    }
  }

  /// Manually locks the app (e.g. from user action or testing).
  void lock() {
    if (state.isEnabled) {
      state = state.copyWith(isLocked: true);
    }
  }

  /// Called when the user signs out: clears lock state so login is unobstructed.
  void resetOnSignOut() {
    state = state.copyWith(isLocked: false);
  }
}

final appLockProvider =
    NotifierProvider<AppLockNotifier, AppLockState>(AppLockNotifier.new);
