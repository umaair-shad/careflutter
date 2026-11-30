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
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Filters mirror what a caregiver actually works on: a live visit first,
/// then requests to answer, confirmed visits ahead, and finished ones in Past.
enum _Tab { active, requested, upcoming, past, all }

/// A visit happening right now (including check-out while notes are pending).
bool _isActive(VisitStatus s) =>
    s == VisitStatus.enRoute ||
    s == VisitStatus.checkedIn ||
    s == VisitStatus.inProgress ||
    s == VisitStatus.checkedOut;

bool _isRequested(VisitStatus s) => s == VisitStatus.requested;

/// Terminal statuses sort into the "Past" section; confirmed visits are upcoming.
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
  BuildContext ctx,
  Translate t,
  VisitStatus s,
) {
  final c = ctx.care;
  switch (s) {
    case VisitStatus.completed:
      return (
        bg: c.feedback('success600'),
        fg: Colors.white,
        label: t('p4Caregiver.status.completed'),
      );
    case VisitStatus.inProgress:
      return (
        bg: c.brand(700),
        fg: Colors.white,
        label: t('p4Caregiver.status.inProgress'),
      );
    case VisitStatus.checkedIn:
      return (
        bg: c.brand(700),
        fg: Colors.white,
        label: t('p4Caregiver.status.checkedIn'),
      );
    case VisitStatus.checkedOut:
      return (
        bg: c.brand(700),
        fg: Colors.white,
        label: t('p4Caregiver.status.checkedOut'),
      );
    case VisitStatus.enRoute:
      return (
        bg: c.accent(600),
        fg: Colors.white,
        label: t('p4Caregiver.status.enRoute'),
      );
    case VisitStatus.confirmed:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Caregiver.status.confirmed'),
      );
    case VisitStatus.cancelled:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.cancelled'),
      );
    case VisitStatus.declined:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.declined'),
      );
    case VisitStatus.requested:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.requested'),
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
  _Tab? _tab;
  DateTime? _date;
  String _query = '';
  String _sort = 'default';

  _Tab _resolvedTab(List<CaregiverVisitListItem> items) =>
      _tab ??
      (items.any((it) => _isActive(it.visit.status)) ? _Tab.active : _Tab.all);

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final t = ref.read(translateProvider);
    final res = await showAppListingFilterSheet<void, String>(
      context: context,
      title: t('p4Caregiver.visits.title'),
      showSearch: false,
      showSingleDate: true,
      dateLabel: t('p4CgReq.filterDate'),
      initialDate: _date,
      sortLabel: t('p4CgReq.sortTitle'),
      sortOptions: [
        FilterOption('newest', t('p4CgReq.newestFirst')),
        FilterOption('oldest', t('p4CgReq.oldestFirst')),
      ],
      initialSort: _sort == 'default' ? null : _sort,
    );
    if (res != null && mounted) {
      setState(() {
        if (res.reset) {
          _date = null;
          _sort = 'default';
          _query = '';
          _searchCtrl.clear();
          return;
        }
        _date = res.date;
        _sort = res.sort ?? 'default';
      });
    }
  }

  List<CaregiverVisitListItem> _filter(
    List<CaregiverVisitListItem> items,
    _Tab activeTab,
  ) {
    final q = _query.trim().toLowerCase();
    final dateKey = _date == null ? null : _ymd(_date!);
    bool inTab(_Tab tab, VisitStatus status) => switch (tab) {
      _Tab.active => _isActive(status),
      _Tab.requested => _isRequested(status),
      _Tab.upcoming => !_isPast(status) && !_isActive(status),
      _Tab.past => _isPast(status),
      _Tab.all => true,
    };

    final out = [
      for (final it in items)
        if (inTab(activeTab, it.visit.status) &&
            (dateKey == null || it.visit.scheduledDate.startsWith(dateKey)) &&
            (q.isEmpty || it.patient.name.toLowerCase().contains(q)))
          it,
    ];
    if (_sort == 'newest') {
      out.sort(
        (a, b) => b.visit.scheduledDate.compareTo(a.visit.scheduledDate),
      );
    } else if (_sort == 'oldest') {
      out.sort(
        (a, b) => a.visit.scheduledDate.compareTo(b.visit.scheduledDate),
      );
    } else {
      // Work Queues read soonest-first; history reads newest-first.
      out.sort(
        (a, b) => activeTab == _Tab.upcoming || activeTab == _Tab.active
            ? a.visit.scheduledDate.compareTo(b.visit.scheduledDate)
            : b.visit.scheduledDate.compareTo(a.visit.scheduledDate),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverVisitsProvider);
    final hasActiveFilters =
        _date != null || _query.isNotEmpty || _sort != 'default';

    return AppScreen(
      title: t('p4Caregiver.visits.title'),
      trailing: IconButton(
        icon: Icon(
          LucideIcons.slidersHorizontal,
          color: hasActiveFilters ? context.care.brand(700) : context.care.text,
        ),
        onPressed: _openFilters,
        tooltip: t('p4CgReq.filter'),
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
              final counts = {
                for (final tab in _Tab.values)
                  tab: items
                      .where(
                        (it) => switch (tab) {
                          _Tab.active => _isActive(it.visit.status),
                          _Tab.requested => _isRequested(it.visit.status),
                          _Tab.upcoming =>
                            !_isPast(it.visit.status) &&
                                !_isActive(it.visit.status),
                          _Tab.past => _isPast(it.visit.status),
                          _Tab.all => true,
                        },
                      )
                      .length,
              };
              final activeTab = _resolvedTab(items);
              return _CategoryTabs(
                selected: activeTab,
                counts: counts,
                t: t,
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
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: context.care.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(color: context.care.brand(200)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.calendar,
                              size: 12,
                              color: context.care.brand(700),
                            ),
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
                              child: Icon(
                                LucideIcons.x,
                                size: 13,
                                color: context.care.brand(700),
                              ),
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
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: context.care.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(color: context.care.brand(200)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.arrowUpDown,
                              size: 12,
                              color: context.care.brand(700),
                            ),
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
                              child: Icon(
                                LucideIcons.x,
                                size: 13,
                                color: context.care.brand(700),
                              ),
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
                final activeTab = _resolvedTab(items);
                final filtered = _filter(items, activeTab);
                if (filtered.isEmpty) {
                  final quietTab =
                      activeTab == _Tab.active && _query.isEmpty && _date == null;
                  return Center(
                    child: EmptyView(
                      icon: quietTab
                          ? LucideIcons.activity
                          : LucideIcons.searchX,
                      title: quietTab
                          ? t('p4Caregiver.visits.activeEmptyTitle')
                          : t('p4CgReq.noMatches'),
                      text: quietTab
                          ? t('p4Caregiver.visits.activeEmptyText')
                          : t('p4CgReq.noMatchesText'),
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
                        item: filtered[i],
                        onOpenVisit: widget.onOpenVisit,
                      ),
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
    required this.counts,
    required this.t,
    required this.onSelect,
  });

  final _Tab selected;
  final Map<_Tab, int> counts;
  final Translate t;
  final ValueChanged<_Tab> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    // Work queues first; "All" stays last so the default (Active) is visible
    // without scrolling on a narrow phone.
    final items = [
      (_Tab.active, t('p4Caregiver.visits.active')),
      (_Tab.requested, t('p4Caregiver.visits.requested')),
      (_Tab.upcoming, t('p4Caregiver.visits.upcoming')),
      (_Tab.past, t('p4Caregiver.visits.past')),
      (_Tab.all, t('p4Caregiver.visits.all')),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (tab, label) in items) ...[
            Padding(
              padding: const EdgeInsets.only(right: Space.xs + 2),
              child: InkWell(
                onTap: () => onSelect(tab),
                borderRadius: BorderRadius.circular(Radii.pill),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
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
                            ),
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
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: selected == tab
                              ? Colors.white.withValues(alpha: 0.25)
                              : c.surfaceMuted,
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Text(
                          '${counts[tab] ?? 0}',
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

  String _formatDate(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month && d.day == now.day) {
      return 'Today, ${d.day} ${_months[d.month - 1]}';
    }
    final tmr = now.add(const Duration(days: 1));
    if (d.year == tmr.year && d.month == tmr.month && d.day == tmr.day) {
      return 'Tomorrow, ${d.day} ${_months[d.month - 1]}';
    }
    return '${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final v = item.visit;
    final b = item.booking;
    final st = _statusChip(context, t, v.status);
    final name = item.patient.name.isEmpty
        ? t('p4Caregiver.visits.patientFallback')
        : item.patient.name;

    return PressScale(
      onTap: () => context.push('/caregiver/visit/${v.id}'),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Avatar(name: name, size: 46),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        name,
                        variant: TypeVariant.body,
                        weight: AppFontWeight.bold,
                        maxLines: 1,
                      ),
                      const SizedBox(height: 2),
                      AppText(
                        _service(t, b.serviceType),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: st.bg,
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                  child: AppText(
                    st.label,
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: st.fg,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.sm + 2),
              child: Divider(height: 1, thickness: 1, color: c.border),
            ),
            Row(
              children: [
                Icon(LucideIcons.calendar, size: 14, color: c.brand(700)),
                const SizedBox(width: 6),
                Expanded(
                  child: AppText(
                    '${_formatDate(v.scheduledDate)} · ${formatTimeRange12(v.timeWindowStart, v.timeWindowEnd)}',
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: c.text,
                    numeric: true,
                    maxLines: 2,
                  ),
                ),
                const SizedBox(width: Space.xs),
                Icon(LucideIcons.chevronRight, size: 16, color: c.textSubtle),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
