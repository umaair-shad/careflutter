import 'package:flutter/material.dart';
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
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;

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
                _CircleIconButton(icon: Icons.arrow_back_rounded, onTap: onBack!),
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
          child: Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

/// Reassurance microcopy pinned under the auth CTA.
class TermsNote extends StatelessWidget {
  const TermsNote({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: AppText(
        'By continuing you agree to our Terms & Privacy Policy',
        variant: TypeVariant.caption,
        color: c.textSubtle,
        align: TextAlign.center,
      ),
    );
  }
}
