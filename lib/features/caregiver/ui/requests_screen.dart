import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/booking.dart';
import '../domain/enums.dart';

/// Incoming bookings still awaiting the caregiver's response.
final _requestsProvider =
    FutureProvider.autoDispose<List<CaregiverBookingListItem>>((ref) async {
  final api = ref.watch(caregiverApiProvider);
  final res = await api.listBookings(
      status: CaregiverBookingStatus.requested, limit: 50);
  return res.items;
});

String _service(Translate t, Specialty s) => switch (s) {
      Specialty.nursing => t('p4Caregiver.service.nursing'),
      Specialty.physiotherapy => t('p4Caregiver.service.physiotherapy'),
      Specialty.postSurgeryCare => t('p4Caregiver.service.postSurgeryCare'),
      Specialty.elderlyCare => t('p4Caregiver.service.elderlyCare'),
      Specialty.doctor => t('p4Caregiver.service.doctor'),
    };

String _date(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  return '${d.day} ${m[d.month - 1]}';
}

String _rupees(int paisa) {
  final r = (paisa / 100).round();
  final s = r.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return 'Rs ${buf.toString()}';
}

/// Caregiver requests inbox: each REQUESTED booking with Accept / Decline.
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(_requestsProvider);
    return AppScreen(
      title: t('p4Caregiver.requests.title'),
      scroll: false,
      child: async.when(
        loading: () => ListView(
          children: List.generate(
            4,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: Space.md),
              child: Skeleton(height: 168),
            ),
          ),
        ),
        error: (e, _) => ErrorView(
            error: e, onRetry: () => ref.invalidate(_requestsProvider)),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.inbox,
                title: t('p4Caregiver.requests.emptyTitle'),
                text: t('p4Caregiver.requests.emptyText'),
              ),
            );
          }
          return RefreshIndicator(
            color: context.care.brand(700),
            onRefresh: () async => ref.invalidate(_requestsProvider),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => Entrance(
                delay: Duration(milliseconds: 60 * (i.clamp(0, 6))),
                child: _RequestCard(item: items[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RequestCard extends ConsumerStatefulWidget {
  const _RequestCard({required this.item});
  final CaregiverBookingListItem item;

  @override
  ConsumerState<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends ConsumerState<_RequestCard> {
  bool _accepting = false;
  bool _declining = false;

  bool get _busy => _accepting || _declining;

  Future<void> _accept() async {
    setState(() => _accepting = true);
    try {
      await ref
          .read(caregiverApiProvider)
          .acceptBooking(widget.item.booking.id);
      if (!mounted) return;
      AppToast.show(context, ref.read(translateProvider)('p4Caregiver.requests.accepted'));
      ref.invalidate(_requestsProvider);
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
      setState(() => _accepting = false);
    }
  }

  Future<void> _decline() async {
    setState(() => _declining = true);
    try {
      await ref
          .read(caregiverApiProvider)
          .declineBooking(widget.item.booking.id);
      if (!mounted) return;
      AppToast.show(context, ref.read(translateProvider)('p4Caregiver.requests.declined'));
      ref.invalidate(_requestsProvider);
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
      setState(() => _declining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final b = widget.item.booking;
    final patient = widget.item.patient;
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: c.feedback('info600')
                        .withValues(alpha: c.isDark ? 0.24 : 0.12),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child: Icon(LucideIcons.userRound,
                    color: c.feedback('info600'), size: 22),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(patient.name,
                        weight: AppFontWeight.bold, maxLines: 1),
                    AppText(_service(t, b.serviceType),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 1),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                    color: c.accent(500)
                        .withValues(alpha: c.isDark ? 0.22 : 0.14),
                    borderRadius: BorderRadius.circular(Radii.pill)),
                child: AppText(_rupees(b.rateSnapshot),
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: c.isDark ? c.accent(400) : c.accent(700),
                    numeric: true),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.surfaceMuted,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Column(
              children: [
                _MetaRow(
                  icon: LucideIcons.calendarDays,
                  label: t('p4Caregiver.requests.date'),
                  value:
                      '${_date(b.startDate)}${b.startDate == b.endDate ? '' : ' – ${_date(b.endDate)}'}',
                ),
                const SizedBox(height: Space.sm),
                _MetaRow(
                  icon: LucideIcons.clock,
                  label: t('p4Caregiver.requests.time'),
                  value: '${b.timeWindowStart}–${b.timeWindowEnd}',
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: t('p4Caregiver.requests.decline'),
                  variant: ButtonVariant.dangerOutline,
                  icon: LucideIcons.x,
                  loading: _declining,
                  onPressed: _busy ? null : _decline,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppButton(
                  label: t('p4Caregiver.requests.accept'),
                  variant: ButtonVariant.success,
                  icon: LucideIcons.check,
                  loading: _accepting,
                  onPressed: _busy ? null : _accept,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow(
      {required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      children: [
        Icon(icon, size: 16, color: c.textMuted),
        const SizedBox(width: Space.sm),
        AppText(label, variant: TypeVariant.small, color: c.textMuted),
        const Spacer(),
        AppText(value,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            numeric: true,
            maxLines: 1),
      ],
    );
  }
}
