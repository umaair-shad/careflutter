import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/content_width.dart';
import 'legal_widgets.dart';

/// Static Terms of Service page. Content is data-driven from the `p4Legal.terms`
/// namespace: paragraph sections and bulleted sections.
///
/// This is reading matter, so the sections are plain prose on the page
/// background — a bold heading, body copy and a hairline rule between
/// sections — rather than a stack of cards.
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
    final c = context.care;
    final t = ref.watch(translateProvider);
    return AppScreen(
      title: t('p4Legal.terms.title'),
      showBack: true,
      child: ContentWidth(
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LegalHeader(
              eyebrow: t('p4Legal.terms.word'),
              // AppScreen already shows this title in the AppBar.
              updated: t('p4Legal.terms.updated'),
              intro: t('p4Legal.terms.intro'),
            ),
            for (final s in _sections) ...[
              const SizedBox(height: Space.xxl),
              Divider(height: 1, thickness: 1, color: c.border),
              const SizedBox(height: Space.xxl),
              AppText(t('p4Legal.terms.s.${s.key}.h'),
                  variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
              const SizedBox(height: Space.md),
              for (var i = 1; i <= s.bullets; i++)
                _Bullet(t('p4Legal.terms.s.${s.key}.b$i'), first: i == 1),
              if (s.para)
                _Para(t('p4Legal.terms.s.${s.key}.p'),
                    top: s.bullets > 0 ? Space.md : 0),
            ],
            const SizedBox(height: Space.xxl),
          ],
        ),
      ),
    );
  }
}

/// A body paragraph on the legal pages: full-strength ink at the body size, so
/// long passages stay comfortable to read in both themes.
class _Para extends StatelessWidget {
  const _Para(this.text, {this.top = 0});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: AppText(text,
          variant: TypeVariant.body, color: context.care.text),
    );
  }
}

/// A bullet row: a small teal dot and wrapped body copy.
class _Bullet extends StatelessWidget {
  const _Bullet(this.text, {this.first = false});
  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 9, right: Space.md),
            decoration:
                BoxDecoration(color: c.primaryText, shape: BoxShape.circle),
          ),
          Expanded(
            child: AppText(text,
                variant: TypeVariant.body, color: c.text),
          ),
        ],
      ),
    );
  }
}
