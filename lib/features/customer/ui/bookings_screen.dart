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
    final res = await showAppListingFilterSheet<_Group, String>(
      context: context,
      title: t('p4Customer.bookings.title'),
      showSearch: false,
      showSingleDate: true,
      dateLabel: 'Date',
      initialDate: _date,
      statusLabel: 'Status Group',
      statusOptions: [
        FilterOption(_Group.all, t('p4Lists.bookings.group.all')),
        FilterOption(_Group.active, t('p4Lists.bookings.group.active')),
        FilterOption(_Group.waiting, t('p4Lists.bookings.group.waiting')),
        FilterOption(_Group.past, t('p4Lists.bookings.group.past')),
      ],
      initialStatus: _group,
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
          _group = _Group.all;
          _date = null;
          _sort = 'newest';
          _query = '';
          _searchCtrl.clear();
          return;
        }
        _group = res.status ?? _Group.all;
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
          const SizedBox(height: Space.md),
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
    return PressScale(
      onTap: () => context.push('/customer/booking/${b.id}'),
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Caregiver avatar (identity line); the list item carries no
                // name, so we show the service + a caregiver tag beside it.
                const TintedIcon(
                  icon: LucideIcons.userRound,
                  tone: IconTone.teal,
                  size: 44,
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(_service(t, b.serviceType),
                          weight: AppFontWeight.bold, maxLines: 1),
                      const SizedBox(height: 1),
                      Row(
                        children: [
                          Icon(LucideIcons.stethoscope,
                              size: 12, color: c.textMuted),
                          const SizedBox(width: 4),
                          AppText(t('p4Lists.bookings.role'),
                              variant: TypeVariant.caption,
                              color: c.textMuted,
                              maxLines: 1),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                      color: st.bg, borderRadius: BorderRadius.circular(999)),
                  child: AppText(st.label,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: st.fg),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            Row(
              children: [
                Icon(LucideIcons.calendar, size: 16, color: c.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: AppText(
                      '${_date(b.startDate)} · ${formatTimeRange12(b.timeWindowStart, b.timeWindowEnd)}',
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ),
                AppText(
                    t('p4Customer.bookings.visits', {'n': item.visits.length}),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: c.brand(700)),
              ],
            ),
            if (due) ...[
              const SizedBox(height: Space.sm),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: c.accent(50),
                  borderRadius: BorderRadius.circular(999),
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
    );
  }

  String _date(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }
}
