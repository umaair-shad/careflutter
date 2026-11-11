import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/core/i18n/messages.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('real i18n assets load and parse for en and ur', () async {
    final msgs = await loadMessages();
    expect(msgs.keys, containsAll(['en', 'ur']));
    for (final locale in ['en', 'ur']) {
      final tree = msgs[locale]!;
      for (final ns in kMessageNamespaces) {
        expect(tree[ns], isA<Map>(), reason: '$locale/$ns.json should be a map');
      }
    }
  });
}
