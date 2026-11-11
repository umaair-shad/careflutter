import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'messages.dart';
import 'settings_controller.dart';
import 'translate.dart';

/// The loaded message trees for every locale (override in `main` with the
/// result of [loadMessages]).
final messagesProvider = Provider<Map<String, MessageTree>>(
  (ref) => throw UnimplementedError('override messagesProvider'),
);

/// A [Translate] for the current locale (falls back to English).
final translateProvider = Provider<Translate>((ref) {
  final msgs = ref.watch(messagesProvider);
  final locale = ref.watch(settingsProvider.select((s) => s.locale));
  final tree = msgs[locale.name] ?? msgs['en']!;
  return Translate(tree);
});
