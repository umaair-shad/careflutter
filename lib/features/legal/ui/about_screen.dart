import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';

/// Static "About Care Saath" page: a solid teal hero, what the marketplace is,
/// who it's for, how verification works, safety, and the Pakistan-first
/// design. All copy from the `p4Legal.about` namespace.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    String tr(String k) => t('p4Legal.about.$k');

    return AppScreen(
      title: tr('title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---- Hero (the page's only filled element) --------------------
          Entrance(
            child: _Hero(
              eyebrow: tr('eyebrow'),
              title: tr('heroTitle'),
              intro: tr('intro'),
            ),
          ),
          const SizedBox(height: Space.xxl),

          // ---- What it is ----------------------------------------------
          _SectionTitle(tr('whatH')),
          const SizedBox(height: Space.sm),
          AppText(tr('whatBody'), color: c.textMuted),
          const SizedBox(height: Space.xxl),

          // ---- Audiences -----------------------------------------------
          _SectionTitle(tr('audiencesTitle')),
          const SizedBox(height: Space.md),
          _RowGroup(
            children: [
              for (var i = 1; i <= 3; i++)
                _FeatureRow(
                  icon: _audienceIcons[i - 1],
                  title: tr('aud${i}T'),
                  body: tr('aud${i}B'),
                ),
            ],
          ),
          const SizedBox(height: Space.xxl),

          // ---- Verification (numbered) ---------------------------------
          _SectionTitle(tr('verifyTitle')),
          const SizedBox(height: Space.md),
          _RowGroup(
            children: [
              for (var i = 1; i <= 4; i++)
                _NumberedRow(
                  number: i,
                  title: tr('ver${i}T'),
                  body: tr('ver${i}B'),
                ),
            ],
          ),
          const SizedBox(height: Space.xxl),

          // ---- Safety ---------------------------------------------------
          _SectionTitle(tr('safetyTitle')),
          const SizedBox(height: Space.md),
          _RowGroup(
            children: [
              for (var i = 1; i <= 4; i++)
                _FeatureRow(
                  icon: _safetyIcons[i - 1],
                  title: tr('saf${i}T'),
                  body: tr('saf${i}B'),
                ),
            ],
          ),
          const SizedBox(height: Space.xxl),

          // ---- Built for Pakistan --------------------------------------
          _SectionTitle(tr('pakistanTitle')),
          const SizedBox(height: Space.md),
          _RowGroup(
            children: [
              for (var i = 1; i <= 4; i++)
                _FeatureRow(
                  icon: _pakistanIcons[i - 1],
                  title: tr('pak${i}T'),
                  body: tr('pak${i}B'),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
        ],
      ),
    );
  }

  static const _audienceIcons = [
    LucideIcons.users,
    LucideIcons.stethoscope,
    LucideIcons.shieldCheck,
  ];
  static const _safetyIcons = [
    LucideIcons.userRound,
    LucideIcons.siren,
    LucideIcons.lock,
    LucideIcons.badgeCheck,
  ];
  static const _pakistanIcons = [
    LucideIcons.languages,
    LucideIcons.wallet,
    LucideIcons.mapPin,
    LucideIcons.globe,
  ];
}

/// Solid teal hero: eyebrow pill, headline and the intro paragraph. Pinned to
/// the fixed brand teal so it matches the onboarding green in dark mode.
class _Hero extends StatelessWidget {
  const _Hero({required this.eyebrow, required this.title, required this.intro});
  final String eyebrow;
  final String title;
  final String intro;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Space.xl),
      decoration: BoxDecoration(
        color: CareColors.brandFixed(700),
        borderRadius: BorderRadius.circular(Radii.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.heartHandshake,
                    size: 14, color: CareColors.accentFixed(400)),
                const SizedBox(width: 6),
                AppText(eyebrow,
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: Colors.white),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          AppText(title,
              variant: TypeVariant.h1,
              weight: AppFontWeight.extrabold,
              color: Colors.white),
          const SizedBox(height: Space.md),
          AppText(intro, color: CareColors.brandFixed(100)),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return AppText(text,
        variant: TypeVariant.lead, weight: AppFontWeight.extrabold);
  }
}

/// A bordered surface holding rows split by hairlines.
class _RowGroup extends StatelessWidget {
  const _RowGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: c.border,
                indent: Space.md,
                endIndent: Space.md,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// A mint icon chip, a bold title and its explanation.
class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, color: c.brand(700), size: 20),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(title,
                    variant: TypeVariant.body, weight: AppFontWeight.bold),
                const SizedBox(height: 2),
                AppText(body, variant: TypeVariant.small, color: c.textMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A numbered step (01, 02, …) with a title and body, used for verification.
class _NumberedRow extends StatelessWidget {
  const _NumberedRow({
    required this.number,
    required this.title,
    required this.body,
  });
  final int number;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: AppText(number.toString().padLeft(2, '0'),
                variant: TypeVariant.small,
                weight: AppFontWeight.extrabold,
                numeric: true,
                color: c.brand(700)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(title,
                    variant: TypeVariant.body, weight: AppFontWeight.bold),
                const SizedBox(height: 2),
                AppText(body, variant: TypeVariant.small, color: c.textMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
