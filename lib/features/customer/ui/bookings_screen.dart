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
import '../data/customer_providers.dart';
import '../domain/booking.dart';
import 'caregiver_profile_screen.dart' show caregiverProfileProvider;

String _service(Translate t, String s) => switch (s) {
  'NURSING' => t('p4Customer.bookings.service.nursing'),
  'PHYSIOTHERAPY' => t('p4Customer.bookings.service.physiotherapy'),
  'POST_SURGERY_CARE' => t('p4Customer.bookings.service.postSurgery'),
  'ELDERLY_CARE' => t('p4Customer.bookings.service.elderly'),
  'DOCTOR' => t('p4Lists.bookings.serviceDoctor'),
  _ => s,
};

({Color bg, Color fg, String label}) _status(
  BuildContext ctx,
  Translate t,
  String s,
) {
  final c = ctx.care;
  switch (s) {
    case 'CONFIRMED':
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Customer.bookings.status.confirmed'),
      );
    case 'IN_PROGRESS':
    case 'EN_ROUTE':
    case 'CHECKED_IN':
    case 'CHECKED_OUT':
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Customer.bookings.status.inProgress'),
      );
    case 'COMPLETED':
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Customer.bookings.status.completed'),
      );
    case 'CANCELLED':
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Customer.bookings.status.cancelled'),
      );
    case 'DECLINED':
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Customer.bookings.status.declined'),
      );
    case 'REQUESTED':
    default:
      return (
        bg: c.surfaceMuted,
        fg: c.textMuted,
        label: t('p4Customer.bookings.status.requested'),
      );
  }
}

/// Which group a booking status falls into, for the group filter.
enum _Group { all, active, waiting, past }

_Group _groupOf(String status) => switch (status) {
  // A booking is active as soon as it is confirmed, and stays active while
  // the visit is happening — matching the labels shown on the cards.
  'CONFIRMED' ||
  'IN_PROGRESS' ||
  'EN_ROUTE' ||
  'CHECKED_IN' ||
  'CHECKED_OUT' => _Group.active,
  'REQUESTED' => _Group.waiting,
  _ => _Group.past, // COMPLETED / CANCELLED / DECLINED
};

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _grouped(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class BookingsScreen extends ConsumerStatefulWidget {
  const BookingsScreen({super.key});

  @override
  ConsumerState<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends ConsumerState<BookingsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  _Group? _group;
  String _sort = 'newest';
  DateTime? _date;

  _Group _resolvedGroup(List<CustomerBookingListItem> items) =>
      _group ??
      (items.any((it) => _groupOf(it.booking.status) == _Group.active)
          ? _Group.active
          : _Group.all);

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final t = ref.read(translateProvider);
    final res = await showAppListingFilterSheet<void, String>(
      context: context,
      title: t('p4Customer.bookings.title'),
      showSearch: false,
      showSingleDate: true,
      dateLabel: t('p4CgReq.filterDate'),
      initialDate: _date,
      sortLabel: t('p4CgReq.sortTitle'),
      sortOptions: [
        FilterOption('newest', t('p4CgReq.newestFirst')),
        FilterOption('oldest', t('p4CgReq.oldestFirst')),
      ],
      initialSort: _sort,
    );
    if (res != null && mounted) {
      setState(() {
        if (res.reset) {
          _date = null;
          _sort = 'newest';
          _query = '';
          _searchCtrl.clear();
          return;
        }
        _date = res.date;
        _sort = res.sort ?? 'newest';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(customerBookingsProvider);
    final hasActiveFilters =
        _query.isNotEmpty || _date != null || _sort != 'newest';

    return AppScreen(
      title: t('p4Customer.bookings.title'),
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
            hint: t('p4Lists.bookings.searchHint'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.sm),
          async.maybeWhen(
            data: (items) {
              final selectedGroup = _resolvedGroup(items);
              final allCount = items.length;
              final activeCount = items
                  .where((it) => _groupOf(it.booking.status) == _Group.active)
                  .length;
              final waitingCount = items
                  .where((it) => _groupOf(it.booking.status) == _Group.waiting)
                  .length;
              final pastCount = items
                  .where((it) => _groupOf(it.booking.status) == _Group.past)
                  .length;

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (grp, label, count) in [
                      (_Group.all, t('p4Lists.bookings.group.all'), allCount),
                      (
                        _Group.active,
                        t('p4Lists.bookings.group.active'),
                        activeCount,
                      ),
                      (
                        _Group.waiting,
                        t('p4Lists.bookings.group.waiting'),
                        waitingCount,
                      ),
                      (
                        _Group.past,
                        t('p4Lists.bookings.group.past'),
                        pastCount,
                      ),
                    ]) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: Space.xs + 2),
                        child: InkWell(
                          onTap: () => setState(() => _group = grp),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: selectedGroup == grp
                                  ? context.care.brand(700)
                                  : context.care.surface,
                              borderRadius: BorderRadius.circular(Radii.pill),
                              border: Border.all(
                                color: selectedGroup == grp
                                    ? context.care.brand(700)
                                    : context.care.border,
                                width: 1,
                              ),
                              boxShadow: selectedGroup == grp
                                  ? [
                                      BoxShadow(
                                        color: context.care
                                            .brand(700)
                                            .withValues(alpha: 0.22),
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
                                    color: selectedGroup == grp
                                        ? Colors.white
                                        : context.care.text,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selectedGroup == grp
                                        ? Colors.white.withValues(alpha: 0.25)
                                        : context.care.surfaceMuted,
                                    borderRadius: BorderRadius.circular(
                                      Radii.pill,
                                    ),
                                  ),
                                  child: Text(
                                    '$count',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: selectedGroup == grp
                                          ? Colors.white
                                          : context.care.textMuted,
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
            },
            orElse: () => const SizedBox.shrink(),
          ),
          if (_date != null || _sort != 'newest') ...[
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
                  if (_sort != 'newest')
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
                              t('p4CgReq.oldestFirst'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.care.brand(700),
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () => setState(() => _sort = 'newest'),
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
                  4,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: Space.md),
                    child: Skeleton(height: 92),
                  ),
                ),
              ),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(customerBookingsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Center(
                    child: EmptyView(
                      icon: LucideIcons.calendarClock,
                      title: t('p4Customer.bookings.emptyTitle'),
                      text: t('p4Customer.bookings.emptyText'),
                    ),
                  );
                }
                final selectedGroup = _resolvedGroup(items);
                final q = _query.trim().toLowerCase();
                final dateKey = _date == null ? null : _ymd(_date!);
                final filtered = items.where((it) {
                  final b = it.booking;
                  final groupOk =
                      selectedGroup == _Group.all ||
                      _groupOf(b.status) == selectedGroup;
                  final qOk =
                      q.isEmpty ||
                      _service(t, b.serviceType).toLowerCase().contains(q) ||
                      b.serviceType.toLowerCase().contains(q);
                  final dateOk =
                      dateKey == null || b.startDate.startsWith(dateKey);
                  return groupOk && qOk && dateOk;
                }).toList();
                if (_sort == 'oldest') {
                  filtered.sort(
                    (a, b) =>
                        a.booking.createdAt.compareTo(b.booking.createdAt),
                  );
                } else {
                  filtered.sort(
                    (a, b) =>
                        b.booking.createdAt.compareTo(a.booking.createdAt),
                  );
                }

                if (filtered.isEmpty) {
                  return Center(
                    child: EmptyView(
                      icon: LucideIcons.searchX,
                      title: t('p4Lists.bookings.noMatch'),
                      text: t('p4Lists.bookings.noMatchText'),
                    ),
                  );
                }

                return RefreshIndicator(
                  color: context.care.brand(700),
                  onRefresh: () async {
                    ref.invalidate(customerBookingsProvider);
                    await ref
                        .read(customerBookingsProvider.future)
                        .catchError((_) => items);
                  },
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: Space.xxl),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: Space.sm + 2),
                    itemBuilder: (_, i) =>
                        _BookingCard(t: t, item: filtered[i]),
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

class _BookingCard extends ConsumerWidget {
  const _BookingCard({required this.t, required this.item});
  final Translate t;
  final CustomerBookingListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final b = item.booking;
    final st = _status(context, t, b.status);
    final visitCount = item.visits.isEmpty ? 1 : item.visits.length;
    final perVisit = (b.rateSnapshot - b.discountAmount).clamp(
      0,
      b.rateSnapshot,
    );
    final totalRs = ((perVisit / 100) * visitCount).round();

    final cg = ref
        .watch(caregiverProfileProvider(b.caregiverId))
        .value
        ?.caregiver;
    final serviceTitle = _service(t, b.serviceType);
    final cgName = (cg?.user.fullName ?? '').trim();
    final headline = cgName.isNotEmpty ? cgName : serviceTitle;

    return PressScale(
      onTap: () => context.push('/customer/booking/${b.id}'),
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: c.isDark
                  ? Colors.black.withValues(alpha: 0.28)
                  : c.cardShadow,
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Avatar(
                  name: headline,
                  photoUrl: cg?.photoUrl,
                  size: 46,
                  colorful: true,
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        headline,
                        variant: TypeVariant.body,
                        weight: AppFontWeight.extrabold,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (cgName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        AppText(
                          serviceTitle,
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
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
            const SizedBox(height: Space.sm + 2),
            // Full-width date & 12-hour time row so nothing ever truncates with "..."
            Wrap(
              spacing: Space.md,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.calendar, size: 13, color: c.brand(700)),
                    const SizedBox(width: 5),
                    AppText(
                      _date(b.startDate),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.semibold,
                      color: c.text,
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.clock, size: 13, color: c.brand(700)),
                    const SizedBox(width: 5),
                    AppText(
                      formatTimeRange12(b.timeWindowStart, b.timeWindowEnd),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.semibold,
                      color: c.text,
                      numeric: true,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: Space.sm + 2),
            Divider(height: 1, color: c.border),
            const SizedBox(height: Space.sm + 2),
            Row(
              children: [
                Icon(
                  b.type == 'RECURRING'
                      ? LucideIcons.repeat
                      : LucideIcons.calendarCheck,
                  size: 13,
                  color: c.textMuted,
                ),
                const SizedBox(width: 5),
                AppText(
                  t('p4Customer.bookings.visits', {'n': visitCount}),
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.semibold,
                  color: c.textMuted,
                ),
                const Spacer(),
                if (totalRs > 0) ...[
                  AppText(
                    'Rs ${_grouped(totalRs)}',
                    variant: TypeVariant.body,
                    weight: AppFontWeight.extrabold,
                    color: c.brand(700),
                    numeric: true,
                  ),
                  const SizedBox(width: 6),
                ],
                Icon(LucideIcons.chevronRight, size: 16, color: c.textSubtle),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _date(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const m = [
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
    return '${d.day} ${m[d.month - 1]}';
  }
}
