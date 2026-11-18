import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Thin key/value interface over the OS secure store, so session storage can be
/// supplied by tests. Tokens live here (Android Keystore / iOS Keychain), never in
/// plain shared_preferences.
abstract interface class SecureKv {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureStorageKv implements SecureKv {
  FlutterSecureStorageKv([FlutterSecureStorage? storage])
      : _s = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _s;

  @override
  Future<String?> read(String key) => _s.read(key: key);

  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _s.delete(key: key);
}
