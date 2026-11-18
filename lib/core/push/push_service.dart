import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Wires FCM to the backend the same way the RN app does: ask permission, get
/// the device token, register it for the signed-in role (POST
/// /notifications/devices) and drop it on sign-out
/// (POST /notifications/devices/remove). Each role uses its own Dio session.
class PushService {
  PushService();

  ({String role, String token})? _registered;

  /// Android 13+ POST_NOTIFICATIONS + FCM authorization in one call.
  /// Called only after a successful login — never on splash/welcome.
  Future<bool> requestPermission() async {
    try {
      final s = await FirebaseMessaging.instance.requestPermission();
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      debugPrint('[push] permission error: $e');
      return false;
    }
  }

  /// Checks the current grant without prompting. Used on session restore so a
  /// returning user is registered for pushes without seeing the OS dialog.
  Future<bool> hasPermission() async {
    try {
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      return s.authorizationStatus == AuthorizationStatus.authorized ||
          s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      debugPrint('[push] settings error: $e');
      return false;
    }
  }

  Future<String?> _token() async {
    try {
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      debugPrint('[push] getToken error: $e');
      return null;
    }
  }

  /// Registers this device for [role] via its [dio]. No-op if already current.
  Future<void> register(String role, Dio dio) async {
    final token = await _token();
    if (token == null) return;
    if (_registered?.role == role && _registered?.token == token) return;
    try {
      await dio.post('/notifications/devices', data: {
        'token': token,
        'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID',
      });
      _registered = (role: role, token: token);
    } catch (e) {
      debugPrint('[push] register error: $e');
    }
  }

  /// Removes this device while the session still exists (call before sign-out).
  Future<void> unregister(Dio dio) async {
    final current = _registered;
    _registered = null;
    if (current == null) return;
    try {
      await dio
          .post('/notifications/devices/remove', data: {'token': current.token})
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Best effort; the backend also prunes dead tokens.
    }
  }
}
