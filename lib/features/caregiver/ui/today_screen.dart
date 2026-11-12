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

/// Reads everything the Today screen renders in parallel.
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

/// Rupees from integer paisa, grouped with thousands separators.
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

/// Premium caregiver home: a gradient hero with avatar + greeting, floating
/// animated stat tiles, an active-visit card, today's schedule and earnings.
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
            minHeight: 200,
            child: Row(
              children: [
                Avatar(name: full, onDark: true, size: 50),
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
            offset: const Offset(0, -34),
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
    final active =
        data.visits.where((v) => _activeStatuses.contains(v.visit.status)).toList();
    final scheduled = data.visits
        .where((v) => !_activeStatuses.contains(v.visit.status))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Floating animated stat tiles.
        Row(
          children: [
            Expanded(
              child: Entrance(
                child: StatTile(
                  filled: true,
                  icon: LucideIcons.wallet,
                  value: _rupees(data.earnings.availableAmount),
                  label: t('p4Caregiver.today.stAvailable'),
                  onTap: () => context.push('/caregiver/earnings'),
                ),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 70),
                child: StatTile(
                  icon: LucideIcons.calendarCheck,
                  tint: c.accent(500),
                  value: '${data.visits.length}',
                  label: t('p4Caregiver.today.stToday'),
                ),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Entrance(
                delay: const Duration(milliseconds: 140),
                child: StatTile(
                  icon: LucideIcons.clipboardList,
                  tint: c.feedback('info600'),
                  value: '${data.requestCount}',
                  label: t('p4Caregiver.today.stRequests'),
                  onTap: () =>
                      ref.read(caregiverTabProvider.notifier).select(1),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),
        if (active.isNotEmpty) ...[
          Entrance(
            delay: const Duration(milliseconds: 180),
            child: _ActiveVisitCard(item: active.first),
          ),
          const SizedBox(height: Space.xl),
        ],
        SectionHeader(title: t('p4Caregiver.today.todaysVisits')),
        if (data.visits.isEmpty)
          PremiumCard(
            padding: EdgeInsets.zero,
            child: EmptyView(
              icon: LucideIcons.calendarCheck,
              title: t('p4Caregiver.today.emptyTitle'),
              text: t('p4Caregiver.today.emptyText'),
            ),
          )
        else
          _ScheduleCard(items: scheduled.isEmpty ? active : scheduled),
        const SizedBox(height: Space.xl),
        _EarningsCard(earnings: data.earnings),
      ],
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
        Row(
          children: [
            Expanded(child: Skeleton(height: 104, radius: 18)),
            SizedBox(width: Space.sm),
            Expanded(child: Skeleton(height: 104, radius: 18)),
            SizedBox(width: Space.sm),
            Expanded(child: Skeleton(height: 104, radius: 18)),
          ],
        ),
        SizedBox(height: Space.xl),
        Skeleton(height: 150, radius: 20),
        SizedBox(height: Space.xl),
        Skeleton(height: 140, radius: 20),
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
        colors: [c.brand(700), c.brand(900)],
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
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                          color: CareColors.accentFixed(400),
                          shape: BoxShape.circle),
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
                    color: Colors.white.withValues(alpha: 0.16),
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
              const Icon(LucideIcons.clock,
                  color: Colors.white70, size: 14),
              const SizedBox(width: 5),
              Flexible(
                child: AppText(
                    '${_service(t, item.booking.serviceType)}  ·  ${item.visit.timeWindowStart}–${item.visit.timeWindowEnd}',
                    variant: TypeVariant.small,
                    color: CareColors.brandFixed(100),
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
            // Time block.
            Container(
              width: 52,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(item.visit.timeWindowStart,
                      variant: TypeVariant.small,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700),
                      numeric: true,
                      maxLines: 1),
                ],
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

class _EarningsCard extends ConsumerWidget {
  const _EarningsCard({required this.earnings});
  final Earnings earnings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return PremiumCard(
      onTap: () => context.push('/caregiver/earnings'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child:
                    Icon(LucideIcons.wallet, color: c.brand(700), size: 19),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppText(t('p4Caregiver.today.availableToWithdraw'),
                    weight: AppFontWeight.semibold, maxLines: 1),
              ),
              Icon(LucideIcons.chevronRight, color: c.textMuted),
            ],
          ),
          const SizedBox(height: Space.md),
          AppText(_rupees(earnings.availableAmount),
              variant: TypeVariant.h1,
              weight: AppFontWeight.extrabold,
              color: c.brand(700),
              numeric: true,
              maxLines: 1),
          const SizedBox(height: Space.lg),
          Row(
            children: [
              Expanded(
                child: _EarningStat(
                  label: t('p4Caregiver.today.statPending'),
                  value: _rupees(earnings.pendingAmount),
                ),
              ),
              Container(width: 1, height: 34, color: c.border),
              Expanded(
                child: _EarningStat(
                  label: t('p4Caregiver.today.statLifetime'),
                  value: _rupees(earnings.lifetimeEarnings),
                ),
              ),
              Container(width: 1, height: 34, color: c.border),
              Expanded(
                child: _EarningStat(
                  label: t('p4Caregiver.today.statVisits'),
                  value: '${earnings.lifetimeVisits}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EarningStat extends StatelessWidget {
  const _EarningStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      children: [
        AppText(value,
            weight: AppFontWeight.bold,
            numeric: true,
            maxLines: 1,
            align: TextAlign.center),
        const SizedBox(height: 2),
        AppText(label,
            variant: TypeVariant.caption,
            color: c.textMuted,
            maxLines: 1,
            align: TextAlign.center),
      ],
    );
  }
}
