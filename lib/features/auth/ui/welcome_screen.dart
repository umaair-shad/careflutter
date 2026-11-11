import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/shadows.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/hero_band.dart';
import '../../../shared/widgets/logo.dart';
import '../../../shared/motion/press_scale.dart';
import '../domain/app_role.dart';

/// First screen: the teal band carries the brand; two large role cards sit low
/// in thumb reach. Ported from RN `WelcomeScreen`.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final locale = ref.watch(settingsProvider.select((s) => s.locale));

    return Scaffold(
      backgroundColor: c.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroBand(
            overlap: 32,
            padding: const EdgeInsets.symmetric(horizontal: Space.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: Space.sm),
                Row(children: const [
                  LogoMark(size: 44, variant: LogoVariant.onDark),
                  SizedBox(width: Space.md),
                  Wordmark(size: 26, light: true),
                ]),
                const SizedBox(height: Space.xl),
                AppText(t('mobile.welcome.tagline'),
                    variant: TypeVariant.display,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white),
                const SizedBox(height: Space.lg),
                Row(children: [
                  Icon(Icons.verified_user_rounded,
                      size: 20, color: CareColors.accentFixed(400)),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: AppText(t('customerA.login.features.verified.text'),
                        variant: TypeVariant.small,
                        color: CareColors.brandFixed(100)),
                  ),
                ]),
                const SizedBox(height: Space.lg),
                AppText(t('mobile.welcome.whoAreYou'),
                    variant: TypeVariant.title,
                    weight: AppFontWeight.bold,
                    color: Colors.white),
              ],
            ),
          ),
          Expanded(
            child: Transform.translate(
              offset: const Offset(0, -32),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                    Space.lg, 0, Space.lg, Space.xl),
                children: [
                  _RoleCard(
                    icon: Icons.medical_services_rounded,
                    tone: FeatureTone.teal,
                    title: t('mobile.welcome.customerTitle'),
                    text: t('mobile.welcome.customerText'),
                    onTap: () =>
                        context.push('/signup', extra: AppRole.customer),
                  ),
                  const SizedBox(height: Space.md),
                  _RoleCard(
                    icon: Icons.volunteer_activism_rounded,
                    tone: FeatureTone.marigold,
                    title: t('mobile.welcome.caregiverTitle'),
                    text: t('mobile.welcome.caregiverText'),
                    onTap: () =>
                        context.push('/signup', extra: AppRole.caregiver),
                  ),
                  const SizedBox(height: Space.sm),
                  PressScale(
                    onTap: () => ref.read(settingsProvider.notifier).setLocale(
                        locale == AppLocale.en ? AppLocale.ur : AppLocale.en),
                    child: Container(
                      height: 46,
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.language_rounded, size: 20, color: c.brand(700)),
                          const SizedBox(width: Space.sm),
                          AppText(t('mobile.welcome.language'),
                              weight: AppFontWeight.semibold, color: c.brand(700)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.tone,
    required this.title,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final FeatureTone tone;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        constraints: const BoxConstraints(minHeight: 96),
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg + 4),
          border: Border.all(color: c.border),
          boxShadow: Shadows.pop(dark: c.isDark),
        ),
        child: Row(
          children: [
            FeatureIcon(icon: icon, tone: tone, size: 60),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(title,
                      variant: TypeVariant.lead, weight: AppFontWeight.bold),
                  const SizedBox(height: 2),
                  AppText(text, variant: TypeVariant.small, color: c.textMuted),
                ],
              ),
            ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.brand(50),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.chevron_right_rounded,
                  size: 20, color: c.brand(700)),
            ),
          ],
        ),
      ),
    );
  }
}
