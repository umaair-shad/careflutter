import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/shadows.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/content_width.dart';
import '../../../shared/widgets/hero_band.dart';
import '../../../shared/widgets/logo.dart';
import '../domain/app_role.dart';

/// First screen: sculpted brand header + two selectable role cards and a
/// Continue CTA. Content and flow from RN `WelcomeScreen`; rendered in the
/// CareSaath teal/gold palette.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  static const _overlap = 40.0;
  AppRole _selected = AppRole.customer;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final locale = ref.watch(settingsProvider.select((s) => s.locale));

    final continueLabel = _selected == AppRole.customer
        ? t('p4Auth.welcome.continueAsCustomer')
        : t('p4Auth.welcome.continueAsCaregiver');

    return Scaffold(
      backgroundColor: c.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroBand(
            overlap: _overlap,
            padding: const EdgeInsets.symmetric(horizontal: Space.xl),
            child: ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const LogoMark(size: 40, variant: LogoVariant.onDark),
                      const SizedBox(width: Space.sm + 2),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Wordmark(size: 22, light: true),
                          AppText(t('p4Auth.welcome.homeHealth'),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: CareColors.brandFixed(200)),
                        ],
                      ),
                      const Spacer(),
                      _ThemeToggle(
                        dark: Theme.of(context).brightness == Brightness.dark,
                        onTap: () => ref
                            .read(settingsProvider.notifier)
                            .setThemePref(
                                Theme.of(context).brightness == Brightness.dark
                                    ? ThemePref.light
                                    : ThemePref.dark),
                      ),
                      const SizedBox(width: Space.sm),
                      _LangToggle(
                        onTap: () => ref
                            .read(settingsProvider.notifier)
                            .setLocale(locale == AppLocale.en
                                ? AppLocale.ur
                                : AppLocale.en),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xl),
                  _Headline(t('mobile.welcome.tagline')),
                  const SizedBox(height: Space.lg),
                  _TrustPill(text: t('customerA.login.features.verified.text')),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Transform.translate(
                offset: const Offset(0, -_overlap),
                child: ContentWidth(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        Space.lg, 0, Space.lg, Space.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Card(
                          overline: t('p4Auth.welcome.chooseJourney'),
                          children: [
                            AppText(t('mobile.welcome.whoAreYou'),
                                variant: TypeVariant.title,
                                weight: AppFontWeight.bold),
                            const SizedBox(height: Space.lg),
                            ...staggered([
                              _RoleRow(
                                icon: LucideIcons.stethoscope,
                                tone: FeatureTone.teal,
                                title: t('mobile.welcome.customerTitle'),
                                text: t('mobile.welcome.customerText'),
                                selectedLabel: t('p4Auth.welcome.selected'),
                                selected: _selected == AppRole.customer,
                                onTap: () => setState(
                                    () => _selected = AppRole.customer),
                              ),
                              const SizedBox(height: Space.md),
                              _RoleRow(
                                icon: LucideIcons.heartHandshake,
                                tone: FeatureTone.marigold,
                                title: t('mobile.welcome.caregiverTitle'),
                                text: t('mobile.welcome.caregiverText'),
                                selectedLabel: t('p4Auth.welcome.selected'),
                                selected: _selected == AppRole.caregiver,
                                onTap: () => setState(
                                    () => _selected = AppRole.caregiver),
                              ),
                            ], start: const Duration(milliseconds: 120)),
                          ],
                        ),
                        const SizedBox(height: Space.lg),
                        AppButton(
                          label: continueLabel,
                          icon: LucideIcons.arrowRight,
                          block: true,
                          onPressed: () =>
                              context.push('/signup', extra: _selected),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: ContentWidth(
              child: Padding(
                padding: const EdgeInsets.only(bottom: Space.xs),
                child: TextButton(
                  onPressed: () => context.push('/login'),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(
                        text: '${t('p4Auth.welcome.haveAccount')} ',
                        style: TextStyle(
                            color: c.textMuted, fontFamily: kFontFamily)),
                    TextSpan(
                        text: t('p4Auth.welcome.signIn'),
                        style: TextStyle(
                            color: c.brand(700),
                            fontWeight: FontWeight.w700,
                            fontFamily: kFontFamily)),
                  ])),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    // Paint the trailing "at home." / last clause in gold where present.
    final idx = text.lastIndexOf(',');
    final head = idx > 0 ? text.substring(0, idx + 1) : text;
    final tail = idx > 0 ? text.substring(idx + 1) : '';
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontFamily: kFontFamily,
          fontSize: 30,
          height: 1.15,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: Colors.white,
        ),
        children: [
          TextSpan(text: head),
          if (tail.isNotEmpty)
            TextSpan(
                text: tail,
                style: TextStyle(color: CareColors.accentFixed(400))),
        ],
      ),
    );
  }
}

class _TrustPill extends StatelessWidget {
  const _TrustPill({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
                color: CareColors.accentFixed(400), shape: BoxShape.circle),
            child: const Icon(LucideIcons.check, size: 12, color: Colors.white),
          ),
          const SizedBox(width: Space.sm),
          Flexible(
            child: AppText(text,
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: CareColors.brandFixed(100),
                maxLines: 3),
          ),
        ],
      ),
    );
  }
}

class _LangToggle extends StatelessWidget {
  const _LangToggle({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.globe,
                size: 15, color: CareColors.accentFixed(400)),
            const SizedBox(width: 5),
            const Text('اردو',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// A round sun/moon pill that flips the app between light and dark, matching
/// the language toggle's on-hero style.
class _ThemeToggle extends StatelessWidget {
  const _ThemeToggle({required this.dark, required this.onTap});
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(dark ? LucideIcons.sun : LucideIcons.moon,
            size: 16, color: CareColors.accentFixed(400)),
      ),
    );
  }
}

/// White rounded container with an overline label.
class _Card extends StatelessWidget {
  const _Card({required this.overline, required this.children});
  final String overline;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: Shadows.pop(dark: c.isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppText(overline,
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.brand(600)),
          const SizedBox(height: Space.xs),
          ...children,
        ],
      ),
    );
  }
}

class _RoleRow extends StatelessWidget {
  const _RoleRow({
    required this.icon,
    required this.tone,
    required this.title,
    required this.text,
    required this.selectedLabel,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final FeatureTone tone;
  final String title;
  final String text;
  final String selectedLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final accent = tone == FeatureTone.teal ? c.brand(700) : c.accent(600);
    return PressScale(
      onTap: onTap,
      scale: 0.99,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: selected ? c.brand(50) : c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(
            color: selected ? c.brand(400) : c.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            FeatureIcon(icon: icon, tone: tone, size: 48),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: AppText(title,
                            variant: TypeVariant.body,
                            weight: AppFontWeight.bold,
                            maxLines: 1),
                      ),
                      if (selected) ...[
                        const SizedBox(width: Space.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: c.brand(700),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: AppText(selectedLabel,
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: Colors.white),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  AppText(text,
                      variant: TypeVariant.small, color: c.textMuted, maxLines: 2),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: selected ? accent : c.surfaceMuted,
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.arrowRight,
                  size: 16, color: selected ? Colors.white : c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
