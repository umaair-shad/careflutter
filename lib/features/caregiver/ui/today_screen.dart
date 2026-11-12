import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../auth/state/auth_controller.dart';
import '../data/caregiver_providers.dart';
import '../domain/booking.dart';
import '../domain/earnings.dart';
import '../domain/enums.dart';
import '../domain/paginated.dart';
import '../domain/visit.dart';

typedef _TodayData = ({
  List<CaregiverVisitListItem> visits,
  int requestCount,
  Earnings earnings,
});

final _todayProvider = FutureProvider.autoDispose<_TodayData>((ref) async {
  final api = ref.watch(caregiverApiProvider);
  final today = _ymd(DateTime.now());
  final visitsF = api.listVisits(date: today, sort: 'asc', limit: 100);
  final requestsF =
      api.listBookings(status: CaregiverBookingStatus.requested, limit: 1);
  final earningsF = api.earnings();
  final Paginated<CaregiverVisitListItem> visits = await visitsF;
  final Paginated<CaregiverBookingListItem> requests = await requestsF;
  final earnings = await earningsF;
  return (
    visits: visits.items,
    requestCount: requests.total,
    earnings: earnings,
  );
});

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _period() {
  final h = DateTime.now().hour;
  return h < 12 ? 'morning' : (h < 17 ? 'afternoon' : 'evening');
}

String _rupees(int paisa) {
  final r = (paisa / 100).round();
  final s = r.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return 'Rs ${r < 0 ? '-' : ''}$buf';
}

const _activeStatuses = {
  VisitStatus.enRoute,
  VisitStatus.checkedIn,
  VisitStatus.inProgress,
};

String _service(Translate t, Specialty s) => switch (s) {
      Specialty.nursing => t('p4Caregiver.service.nursing'),
      Specialty.physiotherapy => t('p4Caregiver.service.physiotherapy'),
      Specialty.postSurgeryCare => t('p4Caregiver.service.postSurgeryCare'),
      Specialty.elderlyCare => t('p4Caregiver.service.elderlyCare'),
      Specialty.doctor => t('p4Caregiver.service.doctor'),
    };

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final full = me?.fullName.trim() ?? '';
    final first = full.isEmpty ? null : full.split(RegExp(r'\s+')).first;
    final greeting = first != null
        ? t('p4Caregiver.today.greetingNamed',
            {'period': _period(), 'name': first})
        : t('p4Caregiver.today.greeting', {'period': _period()});
    final async = ref.watch(_todayProvider);

    return RefreshIndicator(
      color: context.care.brand(700),
      onRefresh: () async {
        ref.invalidate(_todayProvider);
        await ref.read(_todayProvider.future).catchError((_) => (
              visits: <CaregiverVisitListItem>[],
              requestCount: 0,
              earnings: const Earnings(
                availableAmount: 0,
                availableCount: 0,
                pendingAmount: 0,
                pendingCount: 0,
                lifetimeEarnings: 0,
                lifetimeCommission: 0,
                lifetimeVisits: 0,
                recentPayoutRequests: [],
              ),
            ));
      },
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          GradientHeader(
            minHeight: 148,
            child: Row(
              children: [
                Avatar(name: full, onDark: true, size: 48),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(greeting,
                          variant: TypeVariant.h2,
                          weight: AppFontWeight.extrabold,
                          color: Colors.white,
                          maxLines: 1),
                      const SizedBox(height: 2),
                      AppText(t('p4Caregiver.today.subtitle'),
                          variant: TypeVariant.small,
                          color: CareColors.brandFixed(100),
                          maxLines: 1),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                const _BellButton(),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -28),
            child: Padding(
              padding:
                  const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xxl),
              child: async.when(
                loading: () => const _TodaySkeleton(),
                error: (e, _) => ErrorView(
                    error: e, onRetry: () => ref.invalidate(_todayProvider)),
                data: (data) => _TodayBody(ref: ref, data: data),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayBody extends StatelessWidget {
  const _TodayBody({required this.ref, required this.data});
  final WidgetRef ref;
  final _TodayData data;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final active = data.visits
        .where((v) => _activeStatuses.contains(v.visit.status))
        .toList();
    final scheduled = data.visits
        .where((v) => !_activeStatuses.contains(v.visit.status))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Entrance(child: _BalanceCard(earnings: data.earnings)),
        const SizedBox(height: Space.md),
        // Two vibrant metric cards.
        Row(
          children: [
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 70),
                child: _MetricCard(
                  icon: LucideIcons.calendarCheck,
                  value: '${data.visits.length}',
                  label: t('p4Caregiver.today.todaysVisits'),
                  colors: [c.accent(500), c.accent(700)],
                ),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 140),
                child: _MetricCard(
                  icon: LucideIcons.clipboardList,
                  value: '${data.requestCount}',
                  label: t('p4Caregiver.today.newRequests'),
                  colors: [c.feedback('info600'), c.feedback('info700')],
                  onTap: () =>
                      ref.read(caregiverTabProvider.notifier).select(1),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),
        // Quick actions.
        Entrance(
          delay: const Duration(milliseconds: 180),
          child: _QuickActions(t: t),
        ),
        const SizedBox(height: Space.xl),
        if (active.isNotEmpty) ...[
          Entrance(
            delay: const Duration(milliseconds: 220),
            child: _ActiveVisitCard(item: active.first),
          ),
          const SizedBox(height: Space.xl),
        ],
        SectionHeader(title: t('p4Caregiver.today.todaysVisits')),
        if (data.visits.isEmpty)
          _EmptyToday(t: t)
        else
          _ScheduleCard(items: scheduled.isEmpty ? active : scheduled),
      ],
    );
  }
}

/// The focal balance card: a deep teal gradient with a marigold glow, the
/// available balance, a withdraw CTA and inline lifetime stats.
class _BalanceCard extends ConsumerWidget {
  const _BalanceCard({required this.earnings});
  final Earnings earnings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return PressScale(
      onTap: () => context.push('/caregiver/earnings'),
      scale: 0.99,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c.brand(700), c.brand(900)],
            ),
            boxShadow: [
              BoxShadow(
                  color: c.brand(900).withValues(alpha: 0.35),
                  blurRadius: 22,
                  offset: const Offset(0, 10)),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -30,
                top: -40,
                child: _blob(CareColors.accentFixed(400), 150, 0.28),
              ),
              Positioned(
                left: -40,
                bottom: -50,
                child: _blob(CareColors.brandFixed(300), 160, 0.22),
              ),
              Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(Radii.sm + 2)),
                          child: const Icon(LucideIcons.wallet,
                              color: Colors.white, size: 19),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: AppText(
                              t('p4Caregiver.today.availableBalance'),
                              weight: AppFontWeight.semibold,
                              color: CareColors.brandFixed(100),
                              maxLines: 1),
                        ),
                        _WithdrawPill(label: t('p4Caregiver.today.withdraw')),
                      ],
                    ),
                    const SizedBox(height: Space.md),
                    AppText(_rupees(earnings.availableAmount),
                        variant: TypeVariant.display,
                        weight: AppFontWeight.extrabold,
                        color: Colors.white,
                        numeric: true,
                        maxLines: 1),
                    const SizedBox(height: Space.lg),
                    Row(
                      children: [
                        _MiniStat(
                            label: t('p4Caregiver.today.statPending'),
                            value: _rupees(earnings.pendingAmount)),
                        _vdiv(),
                        _MiniStat(
                            label: t('p4Caregiver.today.statLifetime'),
                            value: _rupees(earnings.lifetimeEarnings)),
                        _vdiv(),
                        _MiniStat(
                            label: t('p4Caregiver.today.statVisits'),
                            value: '${earnings.lifetimeVisits}'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _vdiv() => Container(
      width: 1,
      height: 30,
      color: Colors.white.withValues(alpha: 0.18),
      margin: const EdgeInsets.symmetric(horizontal: Space.sm));

  Widget _blob(Color color, double size, double opacity) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: 0),
          ]),
        ),
      );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppText(value,
              weight: AppFontWeight.bold,
              color: Colors.white,
              numeric: true,
              maxLines: 1),
          const SizedBox(height: 1),
          AppText(label,
              variant: TypeVariant.caption,
              color: Colors.white.withValues(alpha: 0.7),
              maxLines: 1),
        ],
      ),
    );
  }
}

class _WithdrawPill extends StatelessWidget {
  const _WithdrawPill({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppText(label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.extrabold,
              color: context.care.brand(800)),
          const SizedBox(width: 3),
          Icon(LucideIcons.arrowRight,
              size: 13, color: context.care.brand(800)),
        ],
      ),
    );
  }
}

/// A vibrant gradient metric card with a big number and a decorative shape.
class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.colors,
    this.onTap,
  });
  final IconData icon;
  final String value;
  final String label;
  final List<Color> colors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(Radii.lg + 4),
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          boxShadow: [
            BoxShadow(
                color: colors.last.withValues(alpha: 0.32),
                blurRadius: 16,
                offset: const Offset(0, 7)),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -18,
              bottom: -18,
              child: Icon(icon,
                  size: 86, color: Colors.white.withValues(alpha: 0.14)),
            ),
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(Radii.sm)),
                    child: Icon(icon, size: 17, color: Colors.white),
                  ),
                  const Spacer(),
                  AppText(value,
                      variant: TypeVariant.h1,
                      weight: AppFontWeight.extrabold,
                      color: Colors.white,
                      numeric: true,
                      maxLines: 1),
                  AppText(label,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.semibold,
                      color: Colors.white.withValues(alpha: 0.9),
                      maxLines: 1),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return card;
    return PressScale(onTap: onTap!, scale: 0.98, child: card);
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      children: [
        _QuickAction(
            icon: LucideIcons.zap,
            label: t('p4Caregiver.today.qaAvailability'),
            color: c.accent(600),
            onTap: () => context.push('/caregiver/availability')),
        _QuickAction(
            icon: LucideIcons.wallet,
            label: t('p4Caregiver.today.qaEarnings'),
            color: c.brand(700),
            onTap: () => context.push('/caregiver/earnings')),
        _QuickAction(
            icon: LucideIcons.shieldAlert,
            label: t('p4Caregiver.today.qaReports'),
            color: c.feedback('danger600'),
            onTap: () => context.push('/caregiver/reports')),
        _QuickAction(
            icon: LucideIcons.userRound,
            label: t('p4Caregiver.today.qaProfile'),
            color: c.feedback('info600'),
            onTap: () => context.push('/caregiver/profile')),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Expanded(
      child: PressScale(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              height: 56,
              width: 56,
              decoration: BoxDecoration(
                color: color.withValues(alpha: c.isDark ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 6),
            AppText(label,
                variant: TypeVariant.caption,
                weight: AppFontWeight.semibold,
                color: c.textMuted,
                maxLines: 1,
                align: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _EmptyToday extends StatelessWidget {
  const _EmptyToday({required this.t});
  final Translate t;
  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [c.brand(50), c.accent(50)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.calendarCheck,
                color: c.brand(600), size: 26),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4Caregiver.today.emptyTitle'),
                    weight: AppFontWeight.bold, maxLines: 1),
                const SizedBox(height: 2),
                AppText(t('p4Caregiver.today.emptyText'),
                    variant: TypeVariant.small,
                    color: c.textMuted,
                    maxLines: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TodaySkeleton extends StatelessWidget {
  const _TodaySkeleton();
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        Skeleton(height: 168, radius: 24),
        SizedBox(height: Space.md),
        Row(children: [
          Expanded(child: Skeleton(height: 120, radius: 18)),
          SizedBox(width: Space.md),
          Expanded(child: Skeleton(height: 120, radius: 18)),
        ]),
        SizedBox(height: Space.xl),
        Skeleton(height: 72, radius: 16),
        SizedBox(height: Space.xl),
        Skeleton(height: 120, radius: 20),
      ],
    );
  }
}

class _BellButton extends StatelessWidget {
  const _BellButton();
  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: () => context.push('/caregiver/notifications'),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: const Icon(LucideIcons.bell, color: Colors.white, size: 21),
      ),
    );
  }
}

class _ActiveVisitCard extends ConsumerWidget {
  const _ActiveVisitCard({required this.item});
  final CaregiverVisitListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return PremiumCard(
      onTap: () => context.push('/caregiver/visit/${item.visit.id}'),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [c.feedback('success600'), c.feedback('success700')],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                          color: Colors.white, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    AppText(t('p4Caregiver.status.inProgress'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: Colors.white),
                  ],
                ),
              ),
              const Spacer(),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle),
                child: const Icon(LucideIcons.arrowRight,
                    color: Colors.white, size: 17),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          AppText(item.patient.name,
              variant: TypeVariant.title,
              weight: AppFontWeight.extrabold,
              color: Colors.white,
              maxLines: 1),
          const SizedBox(height: 3),
          Row(
            children: [
              const Icon(LucideIcons.clock, color: Colors.white70, size: 14),
              const SizedBox(width: 5),
              Flexible(
                child: AppText(
                    '${_service(t, item.booking.serviceType)}  ·  ${item.visit.timeWindowStart}–${item.visit.timeWindowEnd}',
                    variant: TypeVariant.small,
                    color: Colors.white.withValues(alpha: 0.9),
                    maxLines: 1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.items});
  final List<CaregiverVisitListItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  color: c.border,
                  indent: Space.lg,
                  endIndent: Space.lg),
            _VisitRow(item: items[i]),
          ],
        ],
      ),
    );
  }
}

({Color bg, Color fg, String label}) _visitStatus(
    BuildContext ctx, Translate t, VisitStatus s) {
  final c = ctx.care;
  switch (s) {
    case VisitStatus.enRoute:
    case VisitStatus.checkedIn:
    case VisitStatus.inProgress:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.active')
      );
    case VisitStatus.checkedOut:
    case VisitStatus.completed:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Caregiver.status.completed')
      );
    case VisitStatus.declined:
    case VisitStatus.cancelled:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.cancelled')
      );
    case VisitStatus.confirmed:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.confirmed')
      );
    case VisitStatus.requested:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.requested')
      );
  }
}

class _VisitRow extends ConsumerWidget {
  const _VisitRow({required this.item});
  final CaregiverVisitListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final st = _visitStatus(context, t, item.visit.status);
    return PressScale(
      onTap: () => context.push('/caregiver/visit/${item.visit.id}'),
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          children: [
            Container(
              width: 54,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: [c.brand(500), c.brand(700)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Center(
                child: AppText(item.visit.timeWindowStart,
                    variant: TypeVariant.small,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white,
                    numeric: true,
                    maxLines: 1),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(item.patient.name,
                      weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(_service(t, item.booking.serviceType),
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                  color: st.bg,
                  borderRadius: BorderRadius.circular(Radii.pill)),
              child: AppText(st.label,
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: st.fg),
            ),
          ],
        ),
      ),
    );
  }
}
