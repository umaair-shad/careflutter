import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/session/secure_storage.dart';
import 'package:caresaath/core/session/session_store.dart';

class FakeSecureKv implements SecureKv {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
  @override
  Future<void> delete(String key) async => _m.remove(key);
}

void main() {
  const session = Session(
      accessToken: 'a', refreshToken: 'r', phone: '+923001110013');

  test('create hydrates an empty store to null', () async {
    final store = await SessionStore.create('k', kv: FakeSecureKv());
    expect(store.get(), isNull);
  });

  test('set then get round-trips, and notifies', () async {
    final store = await SessionStore.create('k', kv: FakeSecureKv());
    var fired = 0;
    store.addListener(() => fired++);
    await store.set(session);
    expect(store.get(), session);
    expect(fired, 1);
  });

  test('set persists so a new store hydrates it', () async {
    final kv = FakeSecureKv();
    final a = await SessionStore.create('k', kv: kv);
    await a.set(session);
    final b = await SessionStore.create('k', kv: kv);
    expect(b.get(), session);
  });

  test('clear empties and notifies', () async {
    final store = await SessionStore.create('k', kv: FakeSecureKv());
    await store.set(session);
    var fired = 0;
    store.addListener(() => fired++);
    await store.clear();
    expect(store.get(), isNull);
    expect(fired, 1);
  });
}
