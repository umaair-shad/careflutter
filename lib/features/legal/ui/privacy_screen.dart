import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/content_width.dart';
import '../data/editorial_api.dart';
import 'editorial_html_view.dart';
import 'legal_widgets.dart';

/// Privacy Policy screen — loads live content from `GET /api/v1/editorial/pages/privacy`
/// and gracefully falls back to bundled i18n copy when offline.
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
    final c = context.care;
    final t = ref.watch(translateProvider);
    final pageAsync = ref.watch(editorialPageProvider('privacy'));
    final page = pageAsync.asData?.value;

    final updatedText = page?.updatedAt != null
        ? 'Last updated ${DateFormat('MMMM yyyy').format(page!.updatedAt!)}'
        : t('p4Legal.privacy.updated');

    return AppScreen(
      title: page?.title.isNotEmpty == true ? page!.title : t('p4Legal.privacy.title'),
      showBack: true,
      child: ContentWidth(
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(Space.xl),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    CareColors.brandFixed(900),
                    CareColors.brandFixed(700),
                  ],
                ),
                borderRadius: BorderRadius.circular(Radii.card),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(
                    page?.title.isNotEmpty == true
                        ? page!.title
                        : t('p4Legal.privacy.title'),
                    variant: TypeVariant.h2,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white,
                  ),
                  const SizedBox(height: Space.xs),
                  AppText(
                    '$updatedText · Islamic Republic of Pakistan',
                    variant: TypeVariant.small,
                    color: CareColors.brandFixed(100),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.xl),

            if (pageAsync.isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: Space.xxl),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (page != null && page.content.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(Space.lg),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(Radii.card),
                  border: Border.all(color: c.border),
                ),
                child: EditorialHtmlView(html: page.content),
              )
            else ...[
              LegalHeader(
                eyebrow: t('p4Legal.privacy.word'),
                updated: t('p4Legal.privacy.updated'),
                intro: t('p4Legal.privacy.intro'),
              ),
              for (final s in _sections) ...[
                const SizedBox(height: Space.xxl),
                Divider(height: 1, thickness: 1, color: c.border),
                const SizedBox(height: Space.xxl),
                AppText(t('p4Legal.privacy.s.${s.key}.h'),
                    variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
                const SizedBox(height: Space.md),
                for (var i = 1; i <= s.bullets; i++)
                  _Bullet(t('p4Legal.privacy.s.${s.key}.b$i'), first: i == 1),
                if (s.para)
                  _Para(t('p4Legal.privacy.s.${s.key}.p'),
                      top: s.bullets > 0 ? Space.md : 0),
              ],
            ],
            const SizedBox(height: Space.xxl),
          ],
        ),
      ),
    );
  }
}

class _Para extends StatelessWidget {
  const _Para(this.text, {this.top = 0});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: AppText(text, variant: TypeVariant.body, color: context.care.text),
    );
  }
}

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
            child: AppText(text, variant: TypeVariant.body, color: c.text),
          ),
        ],
      ),
    );
  }
}
