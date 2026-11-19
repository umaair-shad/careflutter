import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_listing_filter_sheet.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tinted_icon.dart';
import '../data/caregiver_providers.dart';
import '../domain/enums.dart';
import '../domain/visit.dart';

/// GET /caregiver/visits — the caregiver's scheduled visits.
final caregiverVisitsProvider =
    FutureProvider.autoDispose<List<CaregiverVisitListItem>>((ref) async {
  final page = await ref.watch(caregiverApiProvider).listVisits(limit: 100);
  return page.items;
});

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

enum _Tab { all, upcoming, past }

/// Terminal statuses sort into the "Past" section; everything else is upcoming.
bool _isPast(VisitStatus s) =>
    s == VisitStatus.completed ||
    s == VisitStatus.cancelled ||
    s == VisitStatus.declined;

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _service(Translate t, Specialty s) => switch (s) {
      Specialty.nursing => t('p4Caregiver.service.nursing'),
      Specialty.physiotherapy => t('p4Caregiver.service.physiotherapy'),
      Specialty.postSurgeryCare => t('p4Caregiver.service.postSurgeryCare'),
      Specialty.elderlyCare => t('p4Caregiver.service.elderlyCare'),
      Specialty.doctor => t('p4Caregiver.service.doctor'),
    };

({Color bg, Color fg, String label}) _statusChip(
    BuildContext ctx, Translate t, VisitStatus s) {
  final c = ctx.care;
  switch (s) {
    case VisitStatus.completed:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.completed')
      );
    case VisitStatus.inProgress:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Caregiver.status.inProgress')
      );
    case VisitStatus.checkedIn:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Caregiver.status.checkedIn')
      );
    case VisitStatus.checkedOut:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.checkedOut')
      );
    case VisitStatus.enRoute:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.enRoute')
      );
    case VisitStatus.confirmed:
      return (
        bg: c.surfaceMuted,
        fg: c.textMuted,
        label: t('p4Caregiver.status.confirmed')
      );
    case VisitStatus.cancelled:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.cancelled')
      );
    case VisitStatus.declined:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.declined')
      );
    case VisitStatus.requested:
      return (
        bg: c.surfaceMuted,
        fg: c.textMuted,
        label: t('p4Caregiver.status.requested')
      );
  }
}

/// Scheduled visits with all / upcoming / past tabs, a date filter and a
/// patient-name search — all filtered client-side over the loaded page.
class VisitsScreen extends ConsumerStatefulWidget {
  const VisitsScreen({super.key, this.onOpenVisit});

  /// Called with the tapped visit id. Null until the caregiver router is wired.
  final ValueChanged<String>? onOpenVisit;

  @override
  ConsumerState<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends ConsumerState<VisitsScreen> {
  final _searchCtrl = TextEditingController();
  _Tab _tab = _Tab.all;
  DateTime? _date;
  String _query = '';
  String _sort = 'default';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final t = ref.read(translateProvider);
    final res = await showAppListingFilterSheet<_Tab, String>(
      context: context,
      title: t('p4Caregiver.visits.title'),
      showSearch: false,
      showSingleDate: true,
      dateLabel: t('p4CgReq.filterDate'),
      initialDate: _date,
      statusLabel: 'Category',
      statusOptions: [
        FilterOption(_Tab.all, t('p4CgReq.visitsAll')),
        FilterOption(_Tab.upcoming, t('p4CgReq.visitsUpcoming')),
        FilterOption(_Tab.past, t('p4CgReq.visitsPast')),
      ],
      initialStatus: _tab,
      sortLabel: 'Sort Order',
      sortOptions: const [
        FilterOption('newest', 'Newest first'),
        FilterOption('oldest', 'Oldest first'),
      ],
      initialSort: _sort == 'default' ? null : _sort,
    );
    if (res != null && mounted) {
      setState(() {
        if (res.reset) {
          _tab = _Tab.all;
          _date = null;
          _sort = 'default';
          _query = '';
          _searchCtrl.clear();
          return;
        }
        _tab = res.status ?? _Tab.all;
        _date = res.date;
        _sort = res.sort ?? 'default';
      });
    }
  }

  List<CaregiverVisitListItem> _filter(List<CaregiverVisitListItem> items) {
    final q = _query.trim().toLowerCase();
    final dateKey = _date == null ? null : _ymd(_date!);
    final out = [
      for (final it in items)
        if ((_tab == _Tab.all ||
                (_tab == _Tab.upcoming && !_isPast(it.visit.status)) ||
                (_tab == _Tab.past && _isPast(it.visit.status))) &&
            (dateKey == null ||
                it.visit.scheduledDate.startsWith(dateKey)) &&
            (q.isEmpty || it.patient.name.toLowerCase().contains(q)))
          it,
    ];
    if (_sort == 'newest') {
      out.sort((a, b) => b.visit.scheduledDate.compareTo(a.visit.scheduledDate));
    } else if (_sort == 'oldest') {
      out.sort((a, b) => a.visit.scheduledDate.compareTo(b.visit.scheduledDate));
    } else {
      // Upcoming ascending by date; everything else newest-first.
      out.sort((a, b) => _tab == _Tab.upcoming
          ? a.visit.scheduledDate.compareTo(b.visit.scheduledDate)
          : b.visit.scheduledDate.compareTo(a.visit.scheduledDate));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverVisitsProvider);
    final hasActiveFilters =
        _tab != _Tab.all || _date != null || _query.isNotEmpty || _sort != 'default';

    return AppScreen(
      title: t('p4Caregiver.visits.title'),
      trailing: IconButton(
        icon: Icon(
          LucideIcons.slidersHorizontal,
          color:
              hasActiveFilters ? context.care.brand(700) : context.care.text,
        ),
        onPressed: _openFilters,
        tooltip: 'Filter',
      ),
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSearchField(
            controller: _searchCtrl,
            hint: t('p4CgReq.searchHint'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.sm),
          async.maybeWhen(
            data: (items) {
              final allCount = items.length;
              final upcomingCount =
                  items.where((it) => !_isPast(it.visit.status)).length;
              final pastCount =
                  items.where((it) => _isPast(it.visit.status)).length;
              return _CategoryTabs(
                selected: _tab,
                allCount: allCount,
                upcomingCount: upcomingCount,
                pastCount: pastCount,
                onSelect: (tab) => setState(() => _tab = tab),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
          if (_date != null || _sort != 'default') ...[
            const SizedBox(height: Space.xs + 2),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (_date != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: context.care.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(color: context.care.brand(200)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.calendar,
                                size: 12, color: context.care.brand(700)),
                            const SizedBox(width: 4),
                            Text(
                              _ymd(_date!),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.care.brand(700),
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () => setState(() => _date = null),
                              child: Icon(LucideIcons.x,
                                  size: 13, color: context.care.brand(700)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_sort != 'default')
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: context.care.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(color: context.care.brand(200)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.arrowUpDown,
                                size: 12, color: context.care.brand(700)),
                            const SizedBox(width: 4),
                            Text(
                              _sort == 'newest' ? 'Newest' : 'Oldest',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.care.brand(700),
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () => setState(() => _sort = 'default'),
                              child: Icon(LucideIcons.x,
                                  size: 13, color: context.care.brand(700)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Space.sm),
          Expanded(
            child: async.when(
              loading: () => ListView(
                children: List.generate(
                  5,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: Space.md),
                    child: Skeleton(height: 104),
                  ),
                ),
              ),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(caregiverVisitsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Center(
                    child: EmptyView(
                      icon: LucideIcons.calendarCheck,
                      title: t('p4Caregiver.visits.emptyTitle'),
                      text: t('p4Caregiver.visits.emptyText'),
                    ),
                  );
                }
                final filtered = _filter(items);
                if (filtered.isEmpty) {
                  return Center(
                    child: EmptyView(
                      icon: LucideIcons.searchX,
                      title: t('p4CgReq.noMatches'),
                      text: t('p4CgReq.noMatchesText'),
                    ),
                  );
                }
                return RefreshIndicator(
                  color: context.care.brand(700),
                  onRefresh: () async =>
                      ref.invalidate(caregiverVisitsProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: Space.xl),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: Space.md),
                    itemBuilder: (_, i) => Entrance(
                      delay: Duration(milliseconds: 50 * (i.clamp(0, 6))),
                      child: _VisitCard(
                          item: filtered[i], onOpenVisit: widget.onOpenVisit),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs({
    required this.selected,
    required this.allCount,
    required this.upcomingCount,
    required this.pastCount,
    required this.onSelect,
  });

  final _Tab selected;
  final int allCount;
  final int upcomingCount;
  final int pastCount;
  final ValueChanged<_Tab> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final items = [
      (_Tab.all, 'All Visits', allCount),
      (_Tab.upcoming, 'Upcoming', upcomingCount),
      (_Tab.past, 'Past', pastCount),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (tab, label, count) in items) ...[
            Padding(
              padding: const EdgeInsets.only(right: Space.xs + 2),
              child: InkWell(
                onTap: () => onSelect(tab),
                borderRadius: BorderRadius.circular(Radii.pill),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: selected == tab ? c.brand(700) : c.surface,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(
                      color: selected == tab ? c.brand(700) : c.border,
                      width: 1,
                    ),
                    boxShadow: selected == tab
                        ? [
                            BoxShadow(
                              color: c.brand(700).withValues(alpha: 0.22),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            )
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected == tab ? Colors.white : c.text,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: selected == tab
                              ? Colors.white.withValues(alpha: 0.25)
                              : c.surfaceMuted,
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: selected == tab ? Colors.white : c.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VisitCard extends ConsumerWidget {
  const _VisitCard({required this.item, this.onOpenVisit});
  final CaregiverVisitListItem item;
  final ValueChanged<String>? onOpenVisit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final v = item.visit;
    final b = item.booking;
    final st = _statusChip(context, t, v.status);
    final date = DateTime.tryParse(v.scheduledDate);
    final day = date?.day.toString() ?? '--';
    final mon = date != null ? _months[date.month - 1] : '';
    final name = item.patient.name.isEmpty
        ? t('p4Caregiver.visits.patientFallback')
        : item.patient.name;
    final isToday = v.scheduledDate.startsWith(_ymd(DateTime.now()));
    final isLive = v.status == VisitStatus.inProgress ||
        v.status == VisitStatus.checkedIn ||
        v.status == VisitStatus.enRoute;

    final serviceIcon = switch (b.serviceType) {
      Specialty.doctor => LucideIcons.heartPulse,
      Specialty.nursing => LucideIcons.stethoscope,
      Specialty.physiotherapy => LucideIcons.activity,
      Specialty.postSurgeryCare => LucideIcons.heartHandshake,
      Specialty.elderlyCare => LucideIcons.accessibility,
    };

    return PressScale(
      onTap: () => context.push('/caregiver/visit/${v.id}'),
      child: Container(
        decoration: BoxDecoration(
          color: isLive ? c.brand(50).withValues(alpha: 0.35) : c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(
            color: isLive ? c.brand(400) : c.border,
            width: isLive ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isLive
                  ? c.brand(500).withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: c.isDark ? 0.2 : 0.03),
              blurRadius: isLive ? 12 : 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.card),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isLive)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: 5),
                  color: c.brand(600),
                  child: Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      AppText(
                        v.status == VisitStatus.enRoute
                            ? 'EN ROUTE · SHARING LIVE LOCATION'
                            : (v.status == VisitStatus.checkedIn
                                ? 'CHECKED IN · ARRIVED AT LOCATION'
                                : 'VISIT IN PROGRESS'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.extrabold,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Date tile with Today badge
                    Container(
                      width: 54,
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isToday
                              ? [c.brand(100), c.brand(50)]
                              : [c.surfaceMuted, c.surface],
                        ),
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(
                          color: isToday ? c.brand(300) : c.border,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (isToday)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 1),
                              margin: const EdgeInsets.only(bottom: 2),
                              decoration: BoxDecoration(
                                color: c.brand(700),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                'TODAY',
                                style: TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          AppText(day,
                              variant: isToday
                                  ? TypeVariant.body
                                  : TypeVariant.title,
                              weight: AppFontWeight.extrabold,
                              color: isToday ? c.brand(700) : c.text,
                              numeric: true),
                          AppText(mon.toUpperCase(),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: isToday ? c.brand(600) : c.textMuted),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: AppText(
                                  name,
                                  variant: TypeVariant.body,
                                  weight: AppFontWeight.bold,
                                  maxLines: 1,
                                ),
                              ),
                              const SizedBox(width: Space.xs),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: st.bg,
                                  borderRadius:
                                      BorderRadius.circular(Radii.pill),
                                  border: Border.all(
                                    color: st.fg.withValues(alpha: 0.2),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        color: st.fg,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    AppText(
                                      st.label,
                                      variant: TypeVariant.caption,
                                      weight: AppFontWeight.bold,
                                      color: st.fg,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(serviceIcon,
                                  size: 13, color: c.brand(700)),
                              const SizedBox(width: 4),
                              Expanded(
                                child: AppText(
                                  _service(t, b.serviceType),
                                  variant: TypeVariant.small,
                                  weight: AppFontWeight.semibold,
                                  color: c.brand(700),
                                  maxLines: 1,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.surfaceMuted,
                                  borderRadius:
                                      BorderRadius.circular(Radii.sm),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.clock,
                                        size: 11, color: c.textMuted),
                                    const SizedBox(width: 3),
                                    AppText(
                                      formatTimeRange12(v.timeWindowStart,
                                          v.timeWindowEnd),
                                      variant: TypeVariant.caption,
                                      color: c.textMuted,
                                      numeric: true,
                                    ),
                                  ],
                                ),
                              ),
                              if (item.address.city.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: c.surfaceMuted,
                                    borderRadius:
                                        BorderRadius.circular(Radii.sm),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.mapPin,
                                          size: 11, color: c.textMuted),
                                      const SizedBox(width: 3),
                                      AppText(
                                        item.address.city,
                                        variant: TypeVariant.caption,
                                        color: c.textMuted,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c.surfaceMuted,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(LucideIcons.chevronRight,
                          size: 15, color: c.textMuted),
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
}
