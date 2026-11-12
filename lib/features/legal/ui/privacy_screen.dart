import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/spacing.dart';
import '../../../shared/widgets/app_screen.dart';
import 'legal_widgets.dart';

/// Static Privacy Policy page, data-driven from the `p4Legal.privacy`
/// namespace. The `share` section carries bullets plus a trailing paragraph.
class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  static const _sections = <({String key, int bullets, bool para})>[
    (key: 'collect', bullets: 6, para: false),
    (key: 'use', bullets: 6, para: false),
    (key: 'protect', bullets: 0, para: true),
    (key: 'share', bullets: 4, para: true),
    (key: 'choices', bullets: 4, para: false),
    (key: 'payments', bullets: 0, para: true),
    (key: 'changes', bullets: 0, para: true),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    return AppScreen(
      title: t('p4Legal.privacy.title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LegalHeader(
            eyebrow: t('p4Legal.privacy.word'),
            title: t('p4Legal.privacy.title'),
            updated: t('p4Legal.privacy.updated'),
            intro: t('p4Legal.privacy.intro'),
          ),
          const SizedBox(height: Space.xl),
          for (final s in _sections) ...[
            LegalSection(
              title: t('p4Legal.privacy.s.${s.key}.h'),
              children: [
                for (var i = 1; i <= s.bullets; i++)
                  LegalBullet(t('p4Legal.privacy.s.${s.key}.b$i'),
                      first: i == 1),
                if (s.para)
                  LegalParagraph(t('p4Legal.privacy.s.${s.key}.p'),
                      top: s.bullets > 0 ? Space.md : 0),
              ],
            ),
            const SizedBox(height: Space.md),
          ],
          const SizedBox(height: Space.sm),
        ],
      ),
    );
  }
}
