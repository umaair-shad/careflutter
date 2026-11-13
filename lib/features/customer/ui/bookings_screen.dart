import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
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
    case 'IN_PROGRESS':
      return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: t('p4Customer.bookings.status.active'));
    case 'COMPLETED':
      return (bg: c.brand(50), fg: c.brand(700), label: t('p4Customer.bookings.status.completed'));
    case 'CANCELLED':
    case 'DECLINED':
      return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: t('p4Customer.bookings.status.cancelled'));
    default:
      return (bg: c.accent(50), fg: c.accent(700), label: t('p4Customer.bookings.status.requested'));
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

class BookingsScreen extends ConsumerStatefulWidget {
  const BookingsScreen({super.key});

  @override
  ConsumerState<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends ConsumerState<BookingsScreen> {
  String _query = '';
  _Group _group = _Group.all;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(customerBookingsProvider);
    return AppScreen(
      title: t('p4Customer.bookings.title'),
      scroll: false,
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
          final filtered = items.where((it) {
            final b = it.booking;
            final groupOk = _group == _Group.all || _groupOf(b.status) == _group;
            final qOk = q.isEmpty ||
                _service(t, b.serviceType).toLowerCase().contains(q) ||
                b.serviceType.toLowerCase().contains(q);
            return groupOk && qOk;
          }).toList();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SearchField(
                t: t,
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: Space.md),
              _GroupFilter(
                t: t,
                selected: _group,
                onSelect: (g) => setState(() => _group = g),
              ),
              const SizedBox(height: Space.md),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: EmptyView(
                          icon: LucideIcons.searchX,
                          title: t('p4Lists.bookings.noMatch'),
                          text: t('p4Lists.bookings.noMatchText'),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () async =>
                            ref.invalidate(customerBookingsProvider),
                        child: ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: Space.md),
                          itemBuilder: (_, i) =>
                              _BookingCard(t: t, item: filtered[i]),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.t, required this.onChanged});
  final Translate t;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.search, color: c.textMuted, size: 19),
          const SizedBox(width: Space.sm),
          Expanded(
            child: TextField(
              textAlignVertical: TextAlignVertical.center,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(
                  fontFamily: kFontFamily, fontSize: 15, color: c.text),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false,
                hintText: t('p4Lists.bookings.searchHint'),
                hintStyle: TextStyle(
                    color: c.textMuted, fontFamily: kFontFamily, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupFilter extends StatelessWidget {
  const _GroupFilter({
    required this.t,
    required this.selected,
    required this.onSelect,
  });
  final Translate t;
  final _Group selected;
  final ValueChanged<_Group> onSelect;

  @override
  Widget build(BuildContext context) {
    const groups = <(_Group, String)>[
      (_Group.all, 'all'),
      (_Group.active, 'active'),
      (_Group.waiting, 'waiting'),
      (_Group.past, 'past'),
    ];
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.only(right: Space.sm),
              child: _GroupChip(
                label: t('p4Lists.bookings.group.${g.$2}'),
                selected: selected == g.$1,
                onTap: () => onSelect(g.$1),
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupChip extends StatelessWidget {
  const _GroupChip(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.brand(700) : c.brand(50),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: AppText(label,
            variant: TypeVariant.small,
            weight: AppFontWeight.bold,
            color: selected ? Colors.white : c.brand(700)),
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
          borderRadius: BorderRadius.circular(Radii.lg + 2),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: c.shadow.withValues(alpha: c.isDark ? 0.4 : 0.05),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Caregiver avatar (identity line); the list item carries no
                // name, so we show the service + a caregiver tag beside it.
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      color: c.brand(50), shape: BoxShape.circle),
                  child: Icon(LucideIcons.userRound,
                      color: c.brand(700), size: 22),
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
                      '${_date(b.startDate)} · ${b.timeWindowStart}–${b.timeWindowEnd}',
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
