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
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/tinted_icon.dart';
import '../data/customer_providers.dart';
import '../domain/booking.dart';

String _service(Translate t, String s) => switch (s) {
      'NURSING' => t('p4Customer.bookings.service.nursing'),
      'PHYSIOTHERAPY' => t('p4Customer.bookings.service.physiotherapy'),
      'POST_SURGERY_CARE' => t('p4Customer.bookings.service.postSurgery'),
      'ELDERLY_CARE' => t('p4Customer.bookings.service.elderly'),
      'DOCTOR' => t('p4Lists.bookings.serviceDoctor'),
      _ => s,
    };

({Color bg, Color fg, String label}) _status(
    BuildContext ctx, Translate t, String s) {
  final c = ctx.care;
  switch (s) {
    case 'CONFIRMED':
      return (bg: c.brand(50), fg: c.brand(700), label: t('p4Customer.bookingDetail.bookingStatus.confirmed'));
    case 'IN_PROGRESS':
      return (bg: c.brand(50), fg: c.brand(700), label: t('p4Customer.bookings.status.active'));
    case 'COMPLETED':
      return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: t('p4Customer.bookings.status.completed'));
    case 'CANCELLED':
    case 'DECLINED':
      return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: t('p4Customer.bookings.status.cancelled'));
    default:
      return (bg: c.surfaceMuted, fg: c.textMuted, label: t('p4Customer.bookings.status.requested'));
  }
}

/// Which group a booking status falls into, for the group filter.
enum _Group { all, active, waiting, past }

_Group _groupOf(String status) => switch (status) {
      'CONFIRMED' || 'IN_PROGRESS' => _Group.active,
      'REQUESTED' => _Group.waiting,
      _ => _Group.past, // COMPLETED / CANCELLED / DECLINED
    };

/// A completed booking is where a cash payment is typically confirmed, so we
/// surface a "payment due" hint on it (the list item carries no payment record).
bool _paymentDue(String status) => status == 'COMPLETED';

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class BookingsScreen extends ConsumerStatefulWidget {
  const BookingsScreen({super.key});

  @override
  ConsumerState<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends ConsumerState<BookingsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  _Group _group = _Group.all;
  String _sort = 'newest';
  DateTime? _date;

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
      dateLabel: 'Date',
      initialDate: _date,
      sortLabel: 'Sort Order',
      sortOptions: const [
        FilterOption('newest', 'Newest first'),
        FilterOption('oldest', 'Oldest first'),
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
    final hasActiveFilters = _group != _Group.all ||
        _query.isNotEmpty ||
        _date != null ||
        _sort != 'newest';

    return AppScreen(
      title: t('p4Customer.bookings.title'),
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
            hint: t('p4Lists.bookings.searchHint'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.sm),
          async.maybeWhen(
            data: (items) {
              final allCount = items.length;
              final activeCount =
                  items.where((it) => _groupOf(it.booking.status) == _Group.active).length;
              final waitingCount =
                  items.where((it) => _groupOf(it.booking.status) == _Group.waiting).length;
              final pastCount =
                  items.where((it) => _groupOf(it.booking.status) == _Group.past).length;

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (grp, label, count) in [
                      (_Group.all, 'All Bookings', allCount),
                      (_Group.active, 'Active', activeCount),
                      (_Group.waiting, 'Waiting', waitingCount),
                      (_Group.past, 'Past', pastCount),
                    ]) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: Space.xs + 2),
                        child: InkWell(
                          onTap: () => setState(() => _group = grp),
                          borderRadius: BorderRadius.circular(Radii.pill),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: _group == grp
                                  ? context.care.brand(700)
                                  : context.care.surface,
                              borderRadius: BorderRadius.circular(Radii.pill),
                              border: Border.all(
                                color: _group == grp
                                    ? context.care.brand(700)
                                    : context.care.border,
                                width: 1,
                              ),
                              boxShadow: _group == grp
                                  ? [
                                      BoxShadow(
                                        color: context.care
                                            .brand(700)
                                            .withValues(alpha: 0.22),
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
                                    color: _group == grp
                                        ? Colors.white
                                        : context.care.text,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: _group == grp
                                        ? Colors.white.withValues(alpha: 0.25)
                                        : context.care.surfaceMuted,
                                    borderRadius:
                                        BorderRadius.circular(Radii.pill),
                                  ),
                                  child: Text(
                                    '$count',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: _group == grp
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
                  if (_sort != 'newest')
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
                              'Oldest first',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: context.care.brand(700),
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () => setState(() => _sort = 'newest'),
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
              4,
              (_) => const Padding(
                    padding: EdgeInsets.only(bottom: Space.md),
                    child: Skeleton(height: 92),
                  )),
        ),
        error: (e, _) =>
            ErrorView(error: e, onRetry: () => ref.invalidate(customerBookingsProvider)),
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
          final q = _query.trim().toLowerCase();
          final dateKey = _date == null ? null : _ymd(_date!);
          final filtered = items.where((it) {
            final b = it.booking;
            final groupOk = _group == _Group.all || _groupOf(b.status) == _group;
            final qOk = q.isEmpty ||
                _service(t, b.serviceType).toLowerCase().contains(q) ||
                b.serviceType.toLowerCase().contains(q);
            final dateOk = dateKey == null || b.startDate.startsWith(dateKey);
            return groupOk && qOk && dateOk;
          }).toList();
          if (_sort == 'oldest') {
            filtered.sort(
                (a, b) => a.booking.createdAt.compareTo(b.booking.createdAt));
          } else {
            filtered.sort(
                (a, b) => b.booking.createdAt.compareTo(a.booking.createdAt));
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
            onRefresh: () async =>
                ref.invalidate(customerBookingsProvider),
            child: ListView.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: Space.md),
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

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.t, required this.item});
  final Translate t;
  final CustomerBookingListItem item;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final b = item.booking;
    final st = _status(context, t, b.status);
    final due = _paymentDue(b.status);

    final (serviceIcon, iconTone) = switch (b.serviceType) {
      'DOCTOR' => (LucideIcons.heartPulse, IconTone.rose),
      'PHYSIOTHERAPY' => (LucideIcons.activity, IconTone.blue),
      'POST_SURGERY_CARE' => (LucideIcons.heartHandshake, IconTone.amber),
      'ELDERLY_CARE' => (LucideIcons.accessibility, IconTone.emerald),
      _ => (LucideIcons.stethoscope, IconTone.teal),
    };

    return PressScale(
      onTap: () => context.push('/customer/booking/${b.id}'),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isDark ? 0.2 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TintedIcon(
                    icon: serviceIcon,
                    tone: iconTone,
                    size: 44,
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(_service(t, b.serviceType),
                            variant: TypeVariant.body,
                            weight: AppFontWeight.bold,
                            maxLines: 1),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(LucideIcons.calendar,
                                size: 12, color: c.textMuted),
                            const SizedBox(width: 4),
                            AppText(
                              _date(b.startDate),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.semibold,
                              color: c.textMuted,
                              maxLines: 1,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 9, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: st.bg,
                      borderRadius: BorderRadius.circular(Radii.pill),
                      border: Border.all(
                          color: st.fg.withValues(alpha: 0.2), width: 0.8),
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
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.sm),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.clock, size: 12, color: c.textMuted),
                        const SizedBox(width: 4),
                        AppText(
                          formatTimeRange12(b.timeWindowStart, b.timeWindowEnd),
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          numeric: true,
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.pill),
                      border: Border.all(color: c.brand(200)),
                    ),
                    child: AppText(
                      t('p4Customer.bookings.visits',
                          {'n': item.visits.length}),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: c.brand(700),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(LucideIcons.chevronRight, size: 16, color: c.textSubtle),
                ],
              ),
              if (due) ...[
                const SizedBox(height: Space.sm),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: c.accent(50),
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: c.accent(200)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.wallet, size: 13, color: c.accent(700)),
                      const SizedBox(width: 5),
                      AppText(t('p4Lists.bookings.paymentDue'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: c.accent(700)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _date(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }
}
