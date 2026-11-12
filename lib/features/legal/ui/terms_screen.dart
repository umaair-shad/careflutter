import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/spacing.dart';
import '../../../shared/widgets/app_screen.dart';
import 'legal_widgets.dart';

/// Static Terms of Service page. Content is data-driven from the `p4Legal.terms`
/// namespace: paragraph sections and bulleted sections, premium card per block.
class TermsScreen extends ConsumerWidget {
  const TermsScreen({super.key});

  // Each section is either a paragraph (bullets: 0) or a bulleted list, with an
  // optional trailing paragraph (para: true alongside bullets).
  static const _sections = <({String key, int bullets, bool para})>[
    (key: 'what', bullets: 0, para: true),
    (key: 'accounts', bullets: 3, para: false),
    (key: 'caregivers', bullets: 3, para: false),
    (key: 'bookings', bullets: 4, para: false),
    (key: 'conduct', bullets: 0, para: true),
    (key: 'disputes', bullets: 0, para: true),
    (key: 'liability', bullets: 0, para: true),
    (key: 'changes', bullets: 0, para: true),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    return AppScreen(
      title: t('p4Legal.terms.title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LegalHeader(
            eyebrow: t('p4Legal.terms.word'),
            title: t('p4Legal.terms.title'),
            updated: t('p4Legal.terms.updated'),
            intro: t('p4Legal.terms.intro'),
          ),
          const SizedBox(height: Space.xl),
          for (final s in _sections) ...[
            LegalSection(
              title: t('p4Legal.terms.s.${s.key}.h'),
              children: [
                for (var i = 1; i <= s.bullets; i++)
                  LegalBullet(t('p4Legal.terms.s.${s.key}.b$i'), first: i == 1),
                if (s.para)
                  LegalParagraph(t('p4Legal.terms.s.${s.key}.p'),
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
