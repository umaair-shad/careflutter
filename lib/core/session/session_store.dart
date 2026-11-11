import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'secure_storage.dart';

/// Token pair + the phone it belongs to.
@immutable
class Session {
  const Session({
    required this.accessToken,
    required this.refreshToken,
    required this.phone,
  });

  final String accessToken;
  final String refreshToken;
  final String phone;

  Session copyWith({String? accessToken, String? refreshToken, String? phone}) =>
      Session(
        accessToken: accessToken ?? this.accessToken,
        refreshToken: refreshToken ?? this.refreshToken,
        phone: phone ?? this.phone,
      );

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'phone': phone,
      };

  factory Session.fromJson(Map<String, dynamic> j) => Session(
        accessToken: j['accessToken'] as String,
        refreshToken: j['refreshToken'] as String,
        phone: j['phone'] as String? ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is Session &&
      other.accessToken == accessToken &&
      other.refreshToken == refreshToken &&
      other.phone == phone;

  @override
  int get hashCode => Object.hash(accessToken, refreshToken, phone);
}

/// Secure token store for one role. Customer and caregiver each use their own
/// key. Hydrated into an in-memory cache at [create] so [get] is synchronous;
/// writes persist through to the secure store. A [ChangeNotifier] so a cleared
/// session can drive a redirect to login (ported from
/// `carenative/src/api/session.ts`).
class SessionStore extends ChangeNotifier {
  SessionStore._(this.key, this._kv, this._current);

  static const customerKey = 'caresaath.customer.session';
  static const caregiverKey = 'caresaath.caregiver.session';

  final String key;
  final SecureKv _kv;
  Session? _current;

  static Future<SessionStore> create(String key, {required SecureKv kv}) async {
    Session? initial;
    try {
      final raw = await kv.read(key);
      if (raw != null) {
        initial = Session.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      }
    } catch (_) {
      initial = null;
    }
    return SessionStore._(key, kv, initial);
  }

  Session? get() => _current;

  Future<void> set(Session value) async {
    _current = value;
    notifyListeners();
    await _kv.write(key, jsonEncode(value.toJson()));
  }

  Future<void> clear() async {
    _current = null;
    notifyListeners();
    await _kv.delete(key);
  }
}
