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
      debugPrint('[push] device registered for $role (${token.substring(0, token.length < 12 ? token.length : 12)}…)');
    } catch (e) {
      debugPrint('[push] register error: $e');
    }
  }

  /// Removes this device while the session still exists (call before sign-out).
  /// Falls back to the live FCM token when this instance did not register it
  /// (e.g. after a cold start), then deletes the token locally so even an
  /// in-flight call push cannot ring a signed-out phone.
  Future<void> unregister(Dio dio) async {
    final remembered = _registered?.token;
    final fetched = remembered ?? await _token();
    _registered = null;
    if (fetched != null) {
      try {
        await dio
            .post('/notifications/devices/remove', data: {'token': fetched})
            .timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('[push] unregister failed: $e');
      }
    }
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint('[push] deleteToken failed: $e');
    }
  }
}
