import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/i18n/messages.dart';
import 'package:caresaath/core/i18n/translate.dart';

void main() {
  final tree = {
    'customerA': {
      'shell': {
        'nav': {'home': 'Home', 'bookings': 'Bookings'}
      }
    },
    'auth': {'code': 'Code <b>{n}</b> sent'},
  };

  test('namespaced lookup returns the value', () {
    final t = Translate(tree, namespace: 'customerA');
    expect(t('shell.nav.home'), 'Home');
  });

  test('unknown key returns the full key', () {
    final t = Translate(tree, namespace: 'customerA');
    expect(t('shell.nav.missing'), 'customerA.shell.nav.missing');
  });

  test('call strips tags; raw keeps them', () {
    final t = Translate(tree);
    expect(t('auth.code', {'n': 42}), 'Code 42 sent');
    expect(t.raw('auth.code', {'n': 42}), 'Code <b>42</b> sent');
  });

  test('has reports presence', () {
    final t = Translate(tree, namespace: 'customerA');
    expect(t.has('shell.nav.home'), isTrue);
    expect(t.has('shell.nav.nope'), isFalse);
  });

  test('deepMerge: Urdu falls back to English for untranslated keys', () {
    final en = {
      'a': {'x': 'X-en', 'y': 'Y-en'}
    };
    final ur = {
      'a': {'x': 'X-ur'}
    };
    final merged = deepMerge(en, ur);
    expect((merged['a'] as Map)['x'], 'X-ur');
    expect((merged['a'] as Map)['y'], 'Y-en');
  });
}
