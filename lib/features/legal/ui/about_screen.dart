import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';

/// Static "About Care Saath" page: a premium gradient hero, what the
/// marketplace is, who it's for, how verification works, safety, and the
/// Pakistan-first design. All copy from the `p4Legal.about` namespace.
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
          // ---- Hero -----------------------------------------------------
          Entrance(
            child: _Hero(
              eyebrow: tr('eyebrow'),
              title: tr('heroTitle'),
              intro: tr('intro'),
            ),
          ),
          const SizedBox(height: Space.lg),

          // ---- What it is ----------------------------------------------
          Entrance(
            delay: const Duration(milliseconds: 60),
            child: PremiumCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(tr('whatH'),
                      variant: TypeVariant.title,
                      weight: AppFontWeight.bold),
                  const SizedBox(height: Space.sm),
                  AppText(tr('whatBody'), color: c.textMuted),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.xl),

          // ---- Audiences -----------------------------------------------
          _SectionTitle(tr('audiencesTitle')),
          const SizedBox(height: Space.md),
          for (var i = 1; i <= 3; i++) ...[
            _FeatureCard(
              icon: _audienceIcons[i - 1],
              title: tr('aud${i}T'),
              body: tr('aud${i}B'),
            ),
            if (i < 3) const SizedBox(height: Space.md),
          ],
          const SizedBox(height: Space.xl),

          // ---- Verification (numbered) ---------------------------------
          _SectionTitle(tr('verifyTitle')),
          const SizedBox(height: Space.md),
          PremiumCard(
            child: Column(
              children: [
                for (var i = 1; i <= 4; i++) ...[
                  if (i > 1) const SizedBox(height: Space.lg),
                  _NumberedRow(
                    number: i,
                    title: tr('ver${i}T'),
                    body: tr('ver${i}B'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.xl),

          // ---- Safety ---------------------------------------------------
          _SectionTitle(tr('safetyTitle')),
          const SizedBox(height: Space.md),
          for (var i = 1; i <= 4; i++) ...[
            _FeatureCard(
              icon: _safetyIcons[i - 1],
              title: tr('saf${i}T'),
              body: tr('saf${i}B'),
              accent: true,
            ),
            if (i < 4) const SizedBox(height: Space.md),
          ],
          const SizedBox(height: Space.xl),

          // ---- Built for Pakistan --------------------------------------
          _SectionTitle(tr('pakistanTitle')),
          const SizedBox(height: Space.md),
          for (var i = 1; i <= 4; i++) ...[
            _FeatureCard(
              icon: _pakistanIcons[i - 1],
              title: tr('pak${i}T'),
              body: tr('pak${i}B'),
            ),
            if (i < 4) const SizedBox(height: Space.md),
          ],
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

class _Hero extends StatelessWidget {
  const _Hero({required this.eyebrow, required this.title, required this.intro});
  final String eyebrow;
  final String title;
  final String intro;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.xl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.brand(800), c.brand(600)],
        ),
        borderRadius: BorderRadius.circular(Radii.xl),
        boxShadow: [
          BoxShadow(
            color: c.brand(900).withValues(alpha: 0.30),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -30,
            child: _glow(CareColors.accentFixed(400), 160, 0.22),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: Space.md, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.18)),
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
        ],
      ),
    );
  }

  Widget _glow(Color color, double size, double opacity) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: opacity),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return AppText(text,
        variant: TypeVariant.h2, weight: AppFontWeight.extrabold);
  }
}

/// An icon-chip feature card: a tinted square icon, bold title and body text.
class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.body,
    this.accent = false,
  });
  final IconData icon;
  final String title;
  final String body;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final tint = accent ? c.accent(600) : c.brand(600);
    final chipBg = accent ? c.accent(50) : c.brand(50);
    return PremiumCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: chipBg,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, color: tint, size: 22),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(title, weight: AppFontWeight.bold),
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(number.toString().padLeft(2, '0'),
            variant: TypeVariant.title,
            weight: AppFontWeight.extrabold,
            numeric: true,
            color: c.brand(300)),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText(title, weight: AppFontWeight.bold),
              const SizedBox(height: 2),
              AppText(body, variant: TypeVariant.small, color: c.textMuted),
            ],
          ),
        ),
      ],
    );
  }
}
