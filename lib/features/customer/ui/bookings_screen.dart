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

class BookingsScreen extends ConsumerWidget {
  const BookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(customerBookingsProvider),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => _BookingCard(t: t, item: items[i]),
            ),
          );
        },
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
    return PressScale(
      onTap: () => context.push('/customer/booking/${b.id}'),
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                      color: c.brand(50), borderRadius: BorderRadius.circular(Radii.md)),
                  child: Icon(LucideIcons.stethoscope,
                      color: c.brand(700), size: 22),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: AppText(_service(t, b.serviceType),
                      weight: AppFontWeight.bold, maxLines: 1),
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
                AppText('${_date(b.startDate)} · ${b.timeWindowStart}–${b.timeWindowEnd}',
                    variant: TypeVariant.small, color: c.textMuted),
                const Spacer(),
                AppText(
                    t('p4Customer.bookings.visits',
                        {'n': item.visits.length}),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: c.brand(700)),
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
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }
}
