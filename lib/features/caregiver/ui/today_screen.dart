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
import '../../../shared/widgets/logo.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/theme_toggle.dart';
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
    final async = ref.watch(_todayProvider);
    final topPad = MediaQuery.of(context).padding.top;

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
          // Top area carries a soft mint wash + decorative blobs, like the brand sheet.
          _TopArea(name: full, topPad: topPad, t: t),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.lg, Space.lg, Space.lg, Space.xxl),
            child: async.when(
              loading: () => const _TodaySkeleton(),
              error: (e, _) => Padding(
                padding: const EdgeInsets.only(top: Space.lg),
                child: ErrorView(
                    error: e, onRetry: () => ref.invalidate(_todayProvider)),
              ),
              data: (data) => _TodayBody(ref: ref, data: data),
            ),
          ),
        ],
      ),
    );
  }
}


/// Branded header: logo row, greeting and name, over a soft mint wash with medical motif.
class _TopArea extends StatelessWidget {
  const _TopArea(
      {required this.name, required this.topPad, required this.t});
  final String name;
  final double topPad;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: Container(
        width: double.infinity,
        color: c.brand(50),
        child: Stack(
          children: [
            // Soft decorative blobs and medical stethoscope glow
            Positioned(
              right: -40,
              top: -50,
              child: _blob(c.brand(100), 170),
            ),
            Positioned(
              right: 14,
              top: 70,
              child: Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.brand(200).withValues(alpha: 0.40),
                ),
                alignment: Alignment.center,
                child: Icon(
                  LucideIcons.stethoscope,
                  size: 52,
                  color: c.brand(600).withValues(alpha: 0.45),
                ),
              ),
            ),
            Positioned(
              right: 40,
              bottom: -70,
              child: _blob(c.brand(100).withValues(alpha: 0.7), 140),
            ),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    Space.lg, Space.md, Space.lg, Space.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  Row(
                    children: [
                      const LogoMark(size: 34, variant: LogoVariant.onLight),
                      const SizedBox(width: Space.sm),
                      const Wordmark(size: 21),
                      const Spacer(),
                      const ThemeToggle(size: 22),
                      const SizedBox(width: Space.sm),
                      const LangToggle(),
                      const SizedBox(width: Space.sm),
                      // Notification Bell with unread dot
                      PressScale(
                        onTap: () => context.push('/caregiver/notifications'),
                        child: Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.border),
                            boxShadow: [
                              BoxShadow(
                                color: c.shadow.withValues(alpha: 0.06),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Icon(LucideIcons.bell, size: 20, color: c.text),
                              Positioned(
                                top: -2,
                                right: -2,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: c.feedback('danger600'),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: c.surface, width: 1.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.sm + 2),
                      // Caregiver profile avatar shortcut
                      PressScale(
                        onTap: () => context.push('/caregiver/profile'),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: c.brand(600), width: 1.8),
                            boxShadow: [
                              BoxShadow(
                                color: c.shadow.withValues(alpha: 0.08),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Avatar(
                            name: name.isNotEmpty ? name : 'Caregiver',
                            size: 38,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xl),
                  AppText('${t('p4Caregiver.today.greeting', {
                        'period': _period()
                      })},',
                      variant: TypeVariant.title,
                      weight: AppFontWeight.regular,
                      color: c.textMuted,
                      maxLines: 1),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: AppText(
                            name.isNotEmpty ? name : 'Dr. Ayesha Khan',
                            variant: TypeVariant.h1,
                            weight: AppFontWeight.extrabold,
                            color: c.text,
                            maxLines: 1),
                      ),
                      const SizedBox(width: 6),
                      Icon(LucideIcons.badgeCheck,
                          size: 22, color: c.brand(600)),
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  AppText(t('p4Caregiver.today.subtitle'),
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _blob(Color color, double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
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
        .where((v) => !_activeStatuses.contains(v.visit.status))
        .toList();
    final ordered = [...active, ...scheduled];
    final focus = ordered.isEmpty ? null : ordered.first;
    final rest = ordered.length > 1
        ? ordered.sublist(1)
        : const <CaregiverVisitListItem>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Entrance(
          child: _AvailableTodayCard(
            count: data.visits.length,
            onTap: () => ref.read(caregiverTabProvider.notifier).select(2),
          ),
        ),
        const SizedBox(height: Space.xl),
        Entrance(
          delay: const Duration(milliseconds: 60),
          child: _SectionHead(
            title: t('p4Caregiver.today.quickActions'),
            action: t('p4Caregiver.today.seeAll'),
            onAction: () => ref.read(caregiverTabProvider.notifier).select(4),
          ),
        ),
        const SizedBox(height: Space.md),
        Entrance(
          delay: const Duration(milliseconds: 90),
          child: QuickTiles(t: t, ref: ref),
        ),
        const SizedBox(height: Space.xl),
        Entrance(
          delay: const Duration(milliseconds: 120),
          child: _SectionHead(
            title: t('p4Caregiver.today.upcomingVisit'),
            action: rest.isEmpty ? null : t('p4Caregiver.today.seeAll'),
            onAction: () => ref.read(caregiverTabProvider.notifier).select(2),
          ),
        ),
        const SizedBox(height: Space.md),
        if (focus != null)
          Entrance(
            delay: const Duration(milliseconds: 150),
            child: _UpcomingVisit(item: focus, live: active.isNotEmpty),
          )
        else
          Entrance(
              delay: const Duration(milliseconds: 150), child: _NoVisits(t: t)),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          Entrance(
            delay: const Duration(milliseconds: 180),
            child: _ScheduleList(items: rest),
          ),
        ],
        const SizedBox(height: Space.xl),
        Entrance(
          delay: const Duration(milliseconds: 220),
          child: _EncourageBanner(t: t),
        ),
      ],
    );
  }
}


/// The single deep-teal hero: how much care is on today, with a white CTA.
class _AvailableTodayCard extends ConsumerWidget {
  const _AvailableTodayCard({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return PressScale(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md + 2),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              c.isDark ? const Color(0xFF134E48) : const Color(0xFF0C4D45),
              c.isDark ? const Color(0xFF0F3D38) : const Color(0xFF14685E),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(Radii.xl),
          boxShadow: [
            BoxShadow(
              color: (c.isDark ? const Color(0xFF0C4D45) : c.brand(900))
                  .withValues(alpha: 0.28),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(Radii.md + 2),
              ),
              child: const Icon(LucideIcons.calendarDays,
                  color: Colors.white, size: 25),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(t('p4Caregiver.today.availableToday'),
                      variant: TypeVariant.small,
                      color: Colors.white.withValues(alpha: 0.82),
                      maxLines: 1),
                  const SizedBox(height: 1),
                  AppText(
                      t('p4Caregiver.today.visitsCount', {'n': count}),
                      variant: TypeVariant.title,
                      weight: AppFontWeight.extrabold,
                      color: Colors.white,
                      maxLines: 1),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(Radii.pill),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(t('p4Caregiver.today.viewSchedule'),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.extrabold,
                      color: const Color(0xFF0C4D45)),
                  const SizedBox(width: 3),
                  const Icon(LucideIcons.chevronRight,
                      size: 14, color: Color(0xFF0C4D45)),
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


/// Four colorful squircle tiles with vibrant tinted backgrounds and icons:
/// My Schedule (Blue), My Patients (Purple), Clinical Notes (Emerald Green), Support (Amber/Orange).
class QuickTiles extends StatelessWidget {
  const QuickTiles({super.key, required this.t, required this.ref});
  final Translate t;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isDark = c.isDark;
    return Row(
      children: [
        _QuickTile(
          icon: LucideIcons.calendarDays,
          label: t('p4Caregiver.today.qaSchedule'),
          bgColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF),
          iconColor: const Color(0xFF2563EB),
          onTap: () => ref.read(caregiverTabProvider.notifier).select(2),
        ),
        const SizedBox(width: Space.sm),
        _QuickTile(
          icon: LucideIcons.users,
          label: 'My Patients',
          bgColor: isDark ? const Color(0xFF2E1065) : const Color(0xFFF3E8FF),
          iconColor: const Color(0xFF7E22CE),
          onTap: () => ref.read(caregiverTabProvider.notifier).select(2),
        ),
        const SizedBox(width: Space.sm),
        _QuickTile(
          icon: LucideIcons.wallet,
          label: 'My Earnings',
          bgColor: isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5),
          iconColor: const Color(0xFF059669),
          onTap: () => context.push('/caregiver/earnings'),
        ),
        const SizedBox(width: Space.sm),
        _QuickTile(
          icon: LucideIcons.headset,
          label: t('p4Caregiver.today.qaSupport'),
          bgColor: isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB),
          iconColor: const Color(0xFFD97706),
          onTap: () => context.push('/help'),
        ),
      ],
    );
  }
}


class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bgColor;
  final Color iconColor;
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
              height: 64,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: iconColor, size: 25),
            ),
            const SizedBox(height: 7),
            AppText(
              label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.semibold,
              color: c.text,
              maxLines: 1,
              align: TextAlign.center,
            ),
          ],
        ),
      ),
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
          borderRadius: BorderRadius.circular(Radii.lg + 2),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
              child: Avatar(name: item.patient.name, size: 54),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(item.patient.name,
                      variant: TypeVariant.body,
                      weight: AppFontWeight.extrabold,
                      maxLines: 1),
                  const SizedBox(height: 1),
                  AppText(_service(t, item.booking.serviceType),
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(LucideIcons.clock, size: 13, color: c.textMuted),
                      const SizedBox(width: 5),
                      Flexible(
                        child: AppText(
                            '${item.visit.timeWindowStart} – ${item.visit.timeWindowEnd}',
                            variant: TypeVariant.caption,
                            color: c.textMuted,
                            numeric: true,
                            maxLines: 1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (live) ...[
                  _LivePill(t: t, item: item),
                  const SizedBox(height: Space.sm),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: 7),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.navigation,
                          size: 13, color: c.primaryText),
                      const SizedBox(width: 5),
                      AppText(t('p4Caregiver.today.viewDetails'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: c.text),
                    ],
                  ),
                ),
              ],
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
    final green = c.feedback('success600');
    final status = switch (item.visit.status) {
      VisitStatus.enRoute => t('p4Caregiver.status.enRoute'),
      VisitStatus.checkedIn => t('p4Caregiver.status.checkedIn'),
      VisitStatus.inProgress => t('p4Caregiver.status.inProgress'),
      _ => t('p4Caregiver.status.active'),
    };
    final since = _since();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c.feedback('success50'),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: green, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          AppText(since == null ? status : '$status · $since',
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: green),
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
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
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
                      '${_service(t, item.booking.serviceType)}  ·  ${item.visit.timeWindowStart}',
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
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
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
            onTap: () => context.push('/caregiver/availability'),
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


/// The human note at the bottom of the day — mint, warm, no numbers.
class _EncourageBanner extends StatelessWidget {
  const _EncourageBanner({required this.t});
  final Translate t;
  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.lg + 2),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.heartPulse, size: 26, color: c.brand(700)),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4Caregiver.today.encourageTitle'),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.extrabold,
                    color: c.brand(800),
                    maxLines: 1),
                const SizedBox(height: 1),
                AppText(t('p4Caregiver.today.encourageText'),
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    maxLines: 2),
              ],
            ),
          ),
          Icon(LucideIcons.leaf, size: 26, color: c.brand(200)),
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
        const Skeleton(height: 84, radius: Radii.xl),
        const SizedBox(height: Space.xl),
        const Skeleton(height: 18, width: 130),
        const SizedBox(height: Space.md),
        Row(
          children: List.generate(
            4,
            (i) => Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == 3 ? 0 : Space.sm),
                child: const Skeleton(height: 64, radius: Radii.lg),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.xl),
        const Skeleton(height: 18, width: 130),
        const SizedBox(height: Space.md),
        const Skeleton(height: 92, radius: Radii.lg),
      ],
    );
  }
}

