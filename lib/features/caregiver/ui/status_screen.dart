import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/content_width.dart';
import '../../../shared/widgets/hero_band.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/sign_out_confirm.dart';
import '../../../shared/widgets/states.dart';
import '../../auth/state/auth_controller.dart';
import '../data/caregiver_providers.dart';
import '../domain/caregiver_profile.dart';
import 'suspension_appeal_card.dart';

/// GET /caregiver/profile — carries the strike count and credential reviews that
/// a rejected / suspended caregiver needs (the `Me` ref only has the status).
final cgStatusProfileProvider =
    FutureProvider.autoDispose<MyCaregiverProfile>((ref) {
  return ref.watch(caregiverApiProvider).getProfile();
});

/// The caregiver's verification states while gated out of the working tabs:
/// PENDING (under review), REJECTED (declined, re-apply) and SUSPENDED
/// (strikes + reason). Driven by the caregiver verification status on [Me].
enum _CgStatus { pending, rejected, suspended }

_CgStatus _statusOf(String? wire) => switch (wire) {
      'REJECTED' => _CgStatus.rejected,
      'SUSPENDED' => _CgStatus.suspended,
      _ => _CgStatus.pending,
    };

/// Shown to a caregiver whose profile is submitted but not yet approved (FR-CG2).
class CaregiverStatusScreen extends ConsumerStatefulWidget {
  const CaregiverStatusScreen({super.key});

  @override
  ConsumerState<CaregiverStatusScreen> createState() => _State();
}

class _State extends ConsumerState<CaregiverStatusScreen> {
  /// How far the body overlaps the teal band's rounded bottom.
  static const _overlap = 28.0;

  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await ref.read(authControllerProvider.notifier).reloadMe();
    ref.invalidate(cgStatusProfileProvider);
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final name = me?.fullName.trim() ?? '';
    final status = _statusOf(me?.caregiverProfile?.verificationStatus);

    final (badgeIcon, badgeTint, badgeLabel, title) = switch (status) {
      _CgStatus.pending => (
          LucideIcons.loaderCircle,
          CareColors.accentFixed(400),
          t('p4CaregiverB.status.badge'),
          t('p4CaregiverB.status.underReview'),
        ),
      _CgStatus.rejected => (
          LucideIcons.circleX,
          CareColors.accentFixed(400),
          t('p4CgVisit.status.rejectedBadge'),
          t('p4CgVisit.status.rejectedTitle'),
        ),
      _CgStatus.suspended => (
          LucideIcons.octagonAlert,
          CareColors.accentFixed(400),
          t('p4CgVisit.status.suspendedBadge'),
          t('p4CgVisit.status.suspendedTitle'),
        ),
    };

    return Scaffold(
      backgroundColor: c.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // The screen's single filled element: a solid teal band (no gradient)
          // carrying the sign-out action, the caregiver and their status.
          HeroBand(
            overlap: _overlap,
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => confirmSignOut(context, ref),
                      icon: const Icon(LucideIcons.logOut,
                          size: 18, color: Colors.white),
                      label: AppText(t('p4CaregiverB.status.signOut'),
                          variant: TypeVariant.small,
                          color: Colors.white,
                          weight: AppFontWeight.semibold),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Center(
                    child: Column(
                      children: [
                        if (name.isNotEmpty ||
                            (me?.photoUrl ?? '').trim().isNotEmpty) ...[
                          Avatar(
                            name: name,
                            photoUrl: me?.photoUrl,
                            onDark: true,
                            size: 64,
                          ),
                          const SizedBox(height: Space.lg),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(Radii.pill),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(badgeIcon, size: 13, color: badgeTint),
                              const SizedBox(width: 6),
                              AppText(badgeLabel,
                                  variant: TypeVariant.caption,
                                  weight: AppFontWeight.bold,
                                  color: Colors.white),
                            ],
                          ),
                        ),
                        const SizedBox(height: Space.md),
                        AppText(title,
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
          ),
          Transform.translate(
            offset: const Offset(0, -_overlap),
            child: ContentWidth(
              child: Padding(
                padding:
                    const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    switch (status) {
                      _CgStatus.pending => const _PendingBody(),
                      _CgStatus.rejected => const _RejectedBody(),
                      _CgStatus.suspended => const Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SuspendedBody(),
                            SizedBox(height: Space.lg),
                            SuspensionAppealCard(),
                          ],
                        ),
                    },
                    const SizedBox(height: Space.xxl),
                    AppButton(
                      label: t('p4CaregiverB.status.checkStatus'),
                      icon: LucideIcons.refreshCw,
                      block: true,
                      loading: _checking,
                      onPressed: _check,
                    ),
                    if (status == _CgStatus.rejected) ...[
                      const SizedBox(height: Space.md),
                      AppButton(
                        label: t('p4CgVisit.status.contactSupport'),
                        icon: LucideIcons.lifeBuoy,
                        variant: ButtonVariant.secondary,
                        block: true,
                        onPressed: () => context.push('/help'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// PENDING: the original "under review" explainer + the three-step tracker.
class _PendingBody extends ConsumerWidget {
  const _PendingBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(
          child: PremiumCard(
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
                  child: Icon(LucideIcons.shieldCheck,
                      color: c.brand(700), size: 21),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: AppText(t('p4CaregiverB.status.underReviewBody'),
                      color: c.textMuted),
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
                    variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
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
      ],
    );
  }
}

/// REJECTED: an explainer, the reviewer's reason, and a re-apply action.
class _RejectedBody extends ConsumerWidget {
  const _RejectedBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(cgStatusProfileProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(
          child: _ToneCard(
            icon: LucideIcons.circleX,
            iconBg: c.dangerSoft,
            iconFg: c.feedback('danger700'),
            body: t('p4CgVisit.status.rejectedBody'),
          ),
        ),
        const SizedBox(height: Space.lg),
        Entrance(
          delay: const Duration(milliseconds: 90),
          child: async.when(
            loading: () => const Skeleton(height: 96, radius: 20),
            error: (_, _) => _ReasonCard(
              title: t('p4CgVisit.status.reasonTitle'),
              reason: t('p4CgVisit.status.noReason'),
            ),
            data: (p) {
              final reason = _rejectionReason(p);
              return _ReasonCard(
                title: t('p4CgVisit.status.reasonTitle'),
                reason: reason ?? t('p4CgVisit.status.noReason'),
              );
            },
          ),
        ),
        const SizedBox(height: Space.xl),
        AppButton(
          label: t('p4CgVisit.status.reapply'),
          icon: LucideIcons.upload,
          block: true,
          onPressed: () => context.push('/caregiver/profile'),
        ),
      ],
    );
  }

  /// The newest rejecting review's reason, if any was recorded.
  String? _rejectionReason(MyCaregiverProfile p) {
    for (final r in p.credentialReviews) {
      if (r.decision == 'REJECTED' && (r.reason ?? '').trim().isNotEmpty) {
        return r.reason!.trim();
      }
    }
    return null;
  }
}

/// SUSPENDED: an explainer plus the account's strike count.
class _SuspendedBody extends ConsumerWidget {
  const _SuspendedBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(cgStatusProfileProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(
          child: _ToneCard(
            icon: LucideIcons.octagonAlert,
            iconBg: c.feedback('warning50'),
            iconFg: c.feedback('warning700'),
            body: t('p4CgVisit.status.suspendedBody'),
          ),
        ),
        const SizedBox(height: Space.lg),
        Entrance(
          delay: const Duration(milliseconds: 90),
          child: async.when(
            loading: () => const Skeleton(height: 96, radius: 20),
            error: (_, _) => const SizedBox.shrink(),
            data: (p) {
              final strikes = p.profile.strikeCount;
              final reason = _rejectionReason(p);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StrikeCard(
                    title: t('p4CgVisit.status.strikesTitle'),
                    body: strikes > 0
                        ? t('p4CgVisit.status.strikesBody', {'count': strikes})
                        : t('p4CgVisit.status.noStrikes'),
                    strikes: strikes,
                  ),
                  if (reason != null) ...[
                    const SizedBox(height: Space.lg),
                    _ReasonCard(
                      title: t('p4CgVisit.status.reasonTitle'),
                      reason: reason,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  String? _rejectionReason(MyCaregiverProfile p) {
    for (final r in p.credentialReviews) {
      if (r.decision == 'REJECTED' && (r.reason ?? '').trim().isNotEmpty) {
        return r.reason!.trim();
      }
    }
    return null;
  }
}

/// A coloured icon + explanatory paragraph card (tone set by the caller).
class _ToneCard extends StatelessWidget {
  const _ToneCard({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.body,
  });
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: iconBg, borderRadius: BorderRadius.circular(Radii.md)),
            child: Icon(icon, color: iconFg, size: 21),
          ),
          const SizedBox(width: Space.md),
          Expanded(child: AppText(body, color: c.textMuted)),
        ],
      ),
    );
  }
}

/// The reviewer's decision reason, in a quoted block.
class _ReasonCard extends StatelessWidget {
  const _ReasonCard({required this.title, required this.reason});
  final String title;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.messageSquareWarning,
                  size: 15, color: c.feedback('danger600')),
              const SizedBox(width: 6),
              AppText(title,
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: c.textMuted),
            ],
          ),
          const SizedBox(height: Space.sm),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.dangerSoft,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: c.feedback('danger200')),
            ),
            child: AppText(reason, color: c.feedback('danger700')),
          ),
        ],
      ),
    );
  }
}

/// The account's strike tally, highlighted when non-zero.
class _StrikeCard extends StatelessWidget {
  const _StrikeCard(
      {required this.title, required this.body, required this.strikes});
  final String title;
  final String body;
  final int strikes;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final hot = strikes > 0;
    final fg = hot ? c.feedback('warning700') : c.textMuted;
    return PremiumCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hot ? c.feedback('warning50') : c.surfaceMuted,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(LucideIcons.triangleAlert, color: fg, size: 22),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(title, weight: AppFontWeight.bold),
                const SizedBox(height: 2),
                AppText(body, variant: TypeVariant.small, color: c.textMuted),
              ],
            ),
          ),
          if (hot) ...[
            const SizedBox(width: Space.sm),
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.feedback('warning50'),
                shape: BoxShape.circle,
              ),
              child: AppText('$strikes',
                  variant: TypeVariant.lead,
                  weight: AppFontWeight.extrabold,
                  numeric: true,
                  color: c.feedback('warning700')),
            ),
          ],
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
