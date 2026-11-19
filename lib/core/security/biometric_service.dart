import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

/// Wraps [LocalAuthentication] so biometric operations can be cleanly unit-tested
/// and gracefully handled on devices lacking biometric hardware.
class BiometricService {
  BiometricService([LocalAuthentication? auth])
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  /// Returns true if the device has hardware for biometrics or screen lock.
  Future<bool> isDeviceSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } on PlatformException catch (e) {
      debugPrint('[biometric] isDeviceSupported error: $e');
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Returns true if biometrics can be checked (hardware + enrolled biometrics).
  Future<bool> canCheckBiometrics() async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return false;
      return await _auth.canCheckBiometrics;
    } on PlatformException catch (e) {
      debugPrint('[biometric] canCheckBiometrics error: $e');
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Lists available biometric types (fingerprint, face, iris, etc.).
  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _auth.getAvailableBiometrics();
    } on PlatformException catch (e) {
      debugPrint('[biometric] getAvailableBiometrics error: $e');
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Prompts the native OS biometric sheet (Fingerprint, Face, or Device PIN).
  ///
  /// Never throws: returns true on success, false on user cancel, lock out,
  /// or failure.
  Future<bool> authenticate({
    required String localizedReason,
    bool biometricOnly = false,
  }) async {
    try {
      return await _auth.authenticate(
        localizedReason: localizedReason,
        biometricOnly: biometricOnly,
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException catch (e) {
      debugPrint('[biometric] authenticate LocalAuthException: $e');
      return false;
    } on PlatformException catch (e) {
      debugPrint('[biometric] authenticate error: $e');
      return false;
    } catch (e) {
      debugPrint('[biometric] unexpected authenticate error: $e');
      return false;
    }
  }
}

final biometricServiceProvider =
    Provider<BiometricService>((ref) => BiometricService());
