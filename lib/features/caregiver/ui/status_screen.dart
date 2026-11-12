import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/logo.dart';
import '../../../shared/widgets/premium.dart';
import '../../auth/state/auth_controller.dart';

/// Shown to a caregiver whose profile is submitted but not yet approved (FR-CG2).
class CaregiverStatusScreen extends ConsumerStatefulWidget {
  const CaregiverStatusScreen({super.key});

  @override
  ConsumerState<CaregiverStatusScreen> createState() => _State();
}

class _State extends ConsumerState<CaregiverStatusScreen> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await ref.read(authControllerProvider.notifier).reloadMe();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final name = me?.fullName.trim() ?? '';

    return Scaffold(
      backgroundColor: c.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          GradientHeader(
            minHeight: 320,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () =>
                        ref.read(authControllerProvider.notifier).signOut(),
                    icon: const Icon(LucideIcons.logOut,
                        size: 18, color: Colors.white),
                    label: AppText(t('p4CaregiverB.status.signOut'),
                        color: Colors.white, weight: AppFontWeight.semibold),
                  ),
                ),
                const SizedBox(height: Space.sm),
                Center(
                  child: Column(
                    children: [
                      if (name.isNotEmpty) ...[
                        Avatar(name: name, onDark: true, size: 64),
                        const SizedBox(height: Space.lg),
                      ],
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.loaderCircle,
                                size: 13, color: CareColors.accentFixed(400)),
                            const SizedBox(width: 6),
                            AppText(t('p4CaregiverB.status.badge'),
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: Colors.white),
                          ],
                        ),
                      ),
                      const SizedBox(height: Space.md),
                      AppText(t('p4CaregiverB.status.underReview'),
                          variant: TypeVariant.h1,
                          weight: AppFontWeight.extrabold,
                          color: Colors.white,
                          align: TextAlign.center),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -28),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Entrance(
                    child: PremiumCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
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
                                child: Icon(LucideIcons.shieldCheck,
                                    color: c.brand(700), size: 21),
                              ),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: AppText(
                                  t('p4CaregiverB.status.underReviewBody'),
                                  color: c.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.xl),
                  Entrance(
                    delay: const Duration(milliseconds: 90),
                    child: PremiumCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppText(t('p4CaregiverB.status.stepsTitle'),
                              variant: TypeVariant.lead,
                              weight: AppFontWeight.extrabold),
                          const SizedBox(height: Space.lg),
                          _Step(
                            icon: LucideIcons.fileCheck,
                            title: t('p4CaregiverB.status.step1Title'),
                            text: t('p4CaregiverB.status.step1Text'),
                            state: _StepState.done,
                            showConnector: true,
                          ),
                          _Step(
                            icon: LucideIcons.searchCheck,
                            title: t('p4CaregiverB.status.step2Title'),
                            text: t('p4CaregiverB.status.step2Text'),
                            state: _StepState.active,
                            showConnector: true,
                          ),
                          _Step(
                            icon: LucideIcons.partyPopper,
                            title: t('p4CaregiverB.status.step3Title'),
                            text: t('p4CaregiverB.status.step3Text'),
                            state: _StepState.pending,
                            showConnector: false,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.xxl),
                  AppButton(
                    label: t('p4CaregiverB.status.checkStatus'),
                    icon: LucideIcons.refreshCw,
                    block: true,
                    loading: _checking,
                    onPressed: _check,
                  ),
                  const SizedBox(height: Space.lg),
                  const Center(
                      child: LogoMark(size: 28, variant: LogoVariant.onLight)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _StepState { done, active, pending }

class _Step extends StatelessWidget {
  const _Step({
    required this.icon,
    required this.title,
    required this.text,
    required this.state,
    required this.showConnector,
  });

  final IconData icon;
  final String title;
  final String text;
  final _StepState state;
  final bool showConnector;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final (Color chipBg, Color chipFg) = switch (state) {
      _StepState.done => (c.feedback('success50'), c.feedback('success700')),
      _StepState.active =>
        (c.accent(600).withValues(alpha: c.isDark ? 0.24 : 0.14), c.accent(700)),
      _StepState.pending => (c.surfaceMuted, c.textMuted),
    };
    final titleColor = state == _StepState.pending ? c.textMuted : c.text;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: chipBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                    state == _StepState.done ? LucideIcons.check : icon,
                    size: 19,
                    color: chipFg),
              ),
              if (showConnector)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: c.border,
                  ),
                ),
            ],
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: showConnector ? Space.lg : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 6),
                  AppText(title,
                      weight: AppFontWeight.bold, color: titleColor, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(text,
                      variant: TypeVariant.small, color: c.textMuted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
