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
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/home_header.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../auth/state/auth_controller.dart';
import '../data/caregiver_providers.dart';
import '../domain/booking.dart';
import '../domain/earnings.dart';
import '../domain/enums.dart';
import '../domain/paginated.dart';
import '../domain/visit.dart';
import 'caregiver_radar_panel.dart';

typedef _TodayData = ({
  List<CaregiverVisitListItem> visits,
  int requestCount,
  Earnings earnings,
});

final caregiverTodayProvider = FutureProvider.autoDispose<_TodayData>((ref) async {
  final api = ref.watch(caregiverApiProvider);
  final today = pktDateKey();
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

const _activeStatuses = {
  VisitStatus.enRoute,
  VisitStatus.checkedIn,
  VisitStatus.inProgress,
  VisitStatus.checkedOut,
};

const _upcomingStatuses = {
  VisitStatus.confirmed,
  VisitStatus.requested,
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
    final c = context.care;
    final async = ref.watch(caregiverTodayProvider);
    final unread = ref.watch(caregiverUnreadNotificationsProvider).value ?? 0;

    return ColoredBox(
      color: c.headerBg,
      child: SafeArea(
        bottom: false,
        child: ColoredBox(
          color: c.bg,
          child: RefreshIndicator(
            color: c.brand(700),
            onRefresh: () async {
              ref.invalidate(caregiverTodayProvider);
              ref.invalidate(caregiverRadarProvider);
              ref.invalidate(caregiverHasLiveVisitProvider);
              await ref.read(caregiverTodayProvider.future).catchError((_) => (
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
                // The same shared header the customer role sees — one design, both roles.
                HomeHeader(
                  name: full,
                  greeting: '',
                  subtitle: t('p4Caregiver.today.subtitle'),
                  unreadCount: unread,
                  topPadding: 0,
                  notificationRoute: '/caregiver/notifications',
                ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.lg, Space.lg, Space.lg, Space.xxl),
            child: async.when(
              loading: () => const _TodaySkeleton(),
              error: (e, _) => Padding(
                padding: const EdgeInsets.only(top: Space.lg),
                child: ErrorView(
                    error: e, onRetry: () => ref.invalidate(caregiverTodayProvider)),
              ),
              data: (data) => _TodayBody(ref: ref, data: data),
            ),
          ),
        ],
      ),
          ),
        ),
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
    final active = data.visits
        .where((v) => _activeStatuses.contains(v.visit.status))
        .toList();
    final scheduled = data.visits
        .where((v) => _upcomingStatuses.contains(v.visit.status))
        .toList();
    final ordered = [...active, ...scheduled];
    final focus = ordered.isEmpty ? null : ordered.first;
    final rest = ordered.length > 1
        ? ordered.sublist(1)
        : const <CaregiverVisitListItem>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CaregiverRadarStatusCards(),
        const SizedBox(height: Space.lg),
        Entrance(
          child: _TodayOverviewCard(
            t: t,
            requestCount: data.requestCount,
            todayVisitsCount: ordered.length,
            earnings: data.earnings,
            onOpenRequests: () =>
                ref.read(caregiverTabProvider.notifier).select(1),
            onOpenVisits: () =>
                ref.read(caregiverTabProvider.notifier).select(2),
            onOpenEarnings: () => context.push('/caregiver/earnings'),
          ),
        ),
        const SizedBox(height: Space.lg),
        const CaregiverLiveRadarPanel(),
        const SizedBox(height: Space.xl),
        Entrance(
          delay: const Duration(milliseconds: 60),
          child: _SectionHead(
            title: t('p4Caregiver.today.upNext'),
            action: ordered.isEmpty ? null : t('p4Caregiver.today.seeAll'),
            onAction: () => ref.read(caregiverTabProvider.notifier).select(2),
          ),
        ),
        const SizedBox(height: Space.md),
        if (focus != null)
          Entrance(
            delay: const Duration(milliseconds: 90),
            child: _UpcomingVisit(item: focus, live: active.isNotEmpty),
          )
        else
          Entrance(
            delay: const Duration(milliseconds: 90),
            child: _NoVisits(t: t),
          ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          Entrance(
            delay: const Duration(milliseconds: 120),
            child: _ScheduleList(items: rest),
          ),
        ],
      ],
    );
  }
}


String _rupeesShort(int paisa) {
  final r = (paisa / 100).round();
  final s = r.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return 'Rs ${buf.toString()}';
}

String _todayShortDate() {
  final now = ServerClock.pktNow();
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${days[now.weekday - 1]}, ${now.day} ${months[now.month - 1]}';
}

/// Healthcare-service overview card matching the Customer Home card language:
/// today's date + tiny earnings pill, pending requests & today's visits summary,
/// and a single primary CTA.
class _TodayOverviewCard extends StatelessWidget {
  const _TodayOverviewCard({
    required this.t,
    required this.requestCount,
    required this.todayVisitsCount,
    required this.earnings,
    required this.onOpenRequests,
    required this.onOpenVisits,
    required this.onOpenEarnings,
  });

  final Translate t;
  final int requestCount;
  final int todayVisitsCount;
  final Earnings earnings;
  final VoidCallback onOpenRequests;
  final VoidCallback onOpenVisits;
  final VoidCallback onOpenEarnings;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final hasRequests = requestCount > 0;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.calendarDays, size: 16, color: c.brand(700)),
              const SizedBox(width: 6),
              Expanded(
                child: AppText(
                  _todayShortDate(),
                  variant: TypeVariant.body,
                  weight: AppFontWeight.extrabold,
                  color: c.text,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: Space.sm),
              PressScale(
                onTap: onOpenEarnings,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: c.brand(200)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.wallet, size: 13, color: c.brand(700)),
                      const SizedBox(width: 5),
                      AppText(
                        _rupeesShort(earnings.availableAmount),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: c.brand(700),
                        numeric: true,
                      ),
                      const SizedBox(width: 2),
                      Icon(LucideIcons.chevronRight,
                          size: 13, color: c.brand(700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: _OverviewMetricTile(
                  icon: LucideIcons.inbox,
                  label: t('p4Caregiver.today.requests'),
                  value: '$requestCount',
                  tint: c.accent(600),
                  bg: c.accent(50),
                  onTap: onOpenRequests,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _OverviewMetricTile(
                  icon: LucideIcons.stethoscope,
                  label: t('p4Caregiver.today.todaysVisits'),
                  value: '$todayVisitsCount',
                  tint: c.brand(700),
                  bg: c.brand(50),
                  onTap: onOpenVisits,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          AppButton(
            label: hasRequests
                ? t('p4Caregiver.today.reviewRequests',
                    {'count': '$requestCount'})
                : t('p4Caregiver.today.viewSchedule'),
            icon: hasRequests ? LucideIcons.inbox : LucideIcons.calendarDays,
            block: true,
            onPressed: hasRequests ? onOpenRequests : onOpenVisits,
          ),
        ],
      ),
    );
  }
}

class _OverviewMetricTile extends StatelessWidget {
  const _OverviewMetricTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.tint,
    required this.bg,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color tint;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(icon, size: 17, color: tint),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    value,
                    variant: TypeVariant.lead,
                    weight: AppFontWeight.extrabold,
                    numeric: true,
                    maxLines: 1,
                  ),
                  AppText(
                    label,
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Bold section title with an optional "See All →" link.
class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.title, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      children: [
        Expanded(
          child: AppText(title,
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              color: c.text,
              maxLines: 1),
        ),
        if (action != null && onAction != null)
          PressScale(
            onTap: onAction!,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(action!,
                    variant: TypeVariant.small,
                    weight: AppFontWeight.bold,
                    color: c.primaryText),
                const SizedBox(width: 3),
                Icon(LucideIcons.arrowRight, size: 16, color: c.primaryText),
              ],
            ),
          ),
      ],
    );
  }
}


/// The upcoming (or live) visit, as a white card with a right-side action.
class _UpcomingVisit extends ConsumerWidget {
  const _UpcomingVisit({required this.item, required this.live});
  final CaregiverVisitListItem item;
  final bool live;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return PressScale(
      onTap: () => context.push('/caregiver/visit/${item.visit.id}'),
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
              child: Avatar(name: item.patient.name, size: 50),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppText(item.patient.name,
                            variant: TypeVariant.body,
                            weight: AppFontWeight.extrabold,
                            maxLines: 1),
                      ),
                      if (live) ...[
                        const SizedBox(width: Space.xs),
                        _LivePill(t: t, item: item),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  AppText(_service(t, item.booking.serviceType),
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(LucideIcons.clock, size: 13, color: c.brand(700)),
                      const SizedBox(width: 5),
                      Expanded(
                        child: AppText(
                            formatTimeRange12(item.visit.timeWindowStart,
                                item.visit.timeWindowEnd),
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.semibold,
                            color: c.brand(700),
                            numeric: true,
                            maxLines: 1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.pill),
                border: Border.all(color: c.brand(200)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    t('p4Caregiver.today.view'),
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: c.brand(700),
                  ),
                  const SizedBox(width: 3),
                  Icon(LucideIcons.chevronRight,
                      size: 14, color: c.brand(700)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Says what is actually happening and when — "Checked in · 20m ago" — rather
/// than a generic, attention-grabbing "Live" badge.
class _LivePill extends StatelessWidget {
  const _LivePill({required this.t, required this.item});
  final Translate t;
  final CaregiverVisitListItem item;

  /// Elapsed time since the most recent lifecycle stamp, or null if unknown.
  String? _since() {
    final v = item.visit;
    final stamp = v.checkInAt ?? v.enRouteAt;
    if (stamp == null) return null;
    final dt = DateTime.tryParse(stamp);
    if (dt == null) return null;
    final mins = DateTime.now().difference(dt.toLocal()).inMinutes;
    if (mins < 1) return t('p4Caregiver.today.agoNow');
    if (mins < 60) return t('p4Caregiver.today.agoM', {'n': mins});
    return t('p4Caregiver.today.agoH', {'n': mins ~/ 60});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    // Same palette as the detail screens: travel accent, live teal, done green.
    final Color fg;
    final Color bg;
    final String? label;
    switch (item.visit.status) {
      case VisitStatus.enRoute:
        fg = c.accent(700);
        bg = c.accent(50);
        label = t('p4Caregiver.status.enRoute');
      case VisitStatus.checkedIn:
      case VisitStatus.inProgress:
        fg = c.brand(700);
        bg = c.brand(50);
        label = t('p4Caregiver.status.inProgress');
      case VisitStatus.checkedOut:
        fg = c.feedback('success700');
        bg = c.feedback('success50');
        label = t('p4Caregiver.status.checkedOut');
      default:
        fg = c.textMuted;
        bg = c.surfaceMuted;
        label = null;
    }
    final status = label ?? t('p4Caregiver.status.active');
    final since = _since();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          AppText(since == null ? status : '$status · $since',
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: fg),
        ],
      ),
    );
  }
}


/// Remaining visits for the day, as a compact bordered list.
class _ScheduleList extends StatelessWidget {
  const _ScheduleList({required this.items});
  final List<CaregiverVisitListItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            _VisitRow(item: items[i]),
          ],
        ],
      ),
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
    return PressScale(
      onTap: () => context.push('/caregiver/visit/${item.visit.id}'),
      scale: 0.995,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(LucideIcons.clock, size: 18, color: c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(item.patient.name,
                      variant: TypeVariant.body,
                      weight: AppFontWeight.bold,
                      maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(
                      '${_service(t, item.booking.serviceType)}  ·  ${formatTime12(item.visit.timeWindowStart)}',
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}


/// Illustrated, warm empty state for a day with nothing booked.
class _NoVisits extends StatelessWidget {
  const _NoVisits({required this.t});
  final Translate t;
  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.symmetric(vertical: Space.xl, horizontal: Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
            child: Icon(LucideIcons.calendarCheck,
                size: 30, color: c.brand(600)),
          ),
          const SizedBox(height: Space.md),
          AppText(t('p4Caregiver.today.emptyTitle'),
              variant: TypeVariant.body,
              weight: AppFontWeight.extrabold,
              align: TextAlign.center),
          const SizedBox(height: 4),
          AppText(t('p4Caregiver.today.emptyText'),
              variant: TypeVariant.small,
              color: c.textMuted,
              align: TextAlign.center),
          const SizedBox(height: Space.lg),
          PressScale(
            onTap: () => context.push('/caregiver/profile'),
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: Space.lg, vertical: Space.sm + 2),
              decoration: BoxDecoration(
                color: CareColors.brandFixed(700),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: AppText(t('p4Caregiver.today.setAvailability'),
                  variant: TypeVariant.small,
                  weight: AppFontWeight.bold,
                  color: Colors.white),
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
      children: [
        const Skeleton(height: 84, radius: Radii.card),
        const SizedBox(height: Space.xl),
        const Skeleton(height: 18, width: 130),
        const SizedBox(height: Space.md),
        const Skeleton(height: 92, radius: Radii.lg),
      ],
    );
  }
}

