import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/logo.dart';

/// The teal hero header shared by Login/Signup: back button + logo, then an
/// animated title/subtitle.
class AuthHero extends StatelessWidget {
  const AuthHero({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.badge,
    this.badgeIcon,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;

  /// Small pill above the title (e.g. "Instant passwordless login").
  final String? badge;
  final IconData? badgeIcon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SizedBox(
          height: 48,
          child: Row(
            children: [
              if (onBack != null)
                _CircleIconButton(icon: LucideIcons.arrowLeft, onTap: onBack!),
              const Spacer(),
              const LogoMark(size: 34, variant: LogoVariant.onDark),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: Space.lg),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Column(
              key: ValueKey(title),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badge != null) ...[
                  _HeroBadge(text: badge!, icon: badgeIcon),
                  const SizedBox(height: Space.md),
                ],
                AppText(title,
                    variant: TypeVariant.h1,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white),
                if (subtitle != null) ...[
                  const SizedBox(height: Space.sm),
                  AppText(subtitle!, color: CareColors.brandFixed(100)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroBadge extends StatelessWidget {
  const _HeroBadge({required this.text, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: CareColors.accentFixed(400)),
            const SizedBox(width: 6),
          ],
          AppText(text,
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: Colors.white),
        ],
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: const SizedBox(
          width: 44,
          height: 44,
          child: Icon(LucideIcons.arrowLeft, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

/// Reassurance microcopy pinned under the auth CTA.
class TermsNote extends ConsumerWidget {
  const TermsNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: AppText(
        t('p4Auth.terms.note'),
        variant: TypeVariant.caption,
        color: c.textSubtle,
        align: TextAlign.center,
      ),
    );
  }
}
