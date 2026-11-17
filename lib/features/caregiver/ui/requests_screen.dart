import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_listing_filter_sheet.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/booking.dart';
import '../domain/enums.dart';

/// Incoming bookings still awaiting the caregiver's response.
final _pendingProvider =
    FutureProvider.autoDispose<List<CaregiverBookingListItem>>((ref) async {
  final api = ref.watch(caregiverApiProvider);
  final res = await api.listBookings(
      status: CaregiverBookingStatus.requested, limit: 50);
  return res.items;
});

/// Past requests the caregiver already acted on — accepted (confirmed),
/// declined, cancelled or completed. Merged from the per-status endpoints and
/// sorted newest-first by the booking's last update.
final _historyProvider =
    FutureProvider.autoDispose<List<CaregiverBookingListItem>>((ref) async {
  final api = ref.watch(caregiverApiProvider);
  final results = await Future.wait([
    api.listBookings(status: CaregiverBookingStatus.confirmed, limit: 50),
    api.listBookings(status: CaregiverBookingStatus.declined, limit: 50),
    api.listBookings(status: CaregiverBookingStatus.cancelled, limit: 50),
    api.listBookings(status: CaregiverBookingStatus.completed, limit: 50),
  ]);
  final items = [for (final r in results) ...r.items];
  items.sort((a, b) => b.booking.updatedAt.compareTo(a.booking.updatedAt));
  return items;
});

// Removed _Tab in favor of unified search & header bottom-sheet filters.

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

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Caregiver requests inbox: pending requests with Accept / Decline, plus a
/// history of past requests.
class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  final _searchCtrl = TextEditingController();
  CaregiverBookingStatus? _statusFilter;
  String _query = '';
  String _sort = 'newest';
  DateTime? _date;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final t = ref.read(translateProvider);
    final res = await showAppListingFilterSheet<CaregiverBookingStatus, String>(
      context: context,
      title: t('p4Caregiver.requests.title'),
      showSearch: false,
      showSingleDate: true,
      dateLabel: t('p4CgReq.filterDate'),
      initialDate: _date,
      statusLabel: 'Status',
      statusOptions: [
        FilterOption(CaregiverBookingStatus.requested, t('p4CgReq.tabPending')),
        FilterOption(CaregiverBookingStatus.confirmed, t('p4Caregiver.status.confirmed')),
        FilterOption(CaregiverBookingStatus.completed, t('p4Caregiver.status.completed')),
        FilterOption(CaregiverBookingStatus.cancelled, t('p4Caregiver.status.cancelled')),
        FilterOption(CaregiverBookingStatus.declined, t('p4Caregiver.status.declined')),
      ],
      initialStatus: _statusFilter,
      sortLabel: 'Sort Order',
      sortOptions: const [
        FilterOption('newest', 'Newest first'),
        FilterOption('oldest', 'Oldest first'),
      ],
      initialSort: _sort,
    );
    if (res != null && mounted) {
      setState(() {
        _statusFilter = res.status;
        _date = res.date;
        _sort = res.sort ?? 'newest';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final hasActiveFilters = _statusFilter != null ||
        _query.isNotEmpty ||
        _date != null ||
        _sort != 'newest';

    return AppScreen(
      title: t('p4Caregiver.requests.title'),
      showBack: true,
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
          AppTextField(
            controller: _searchCtrl,
            hint: t('p4CgReq.searchHint'),
            prefix: const Icon(LucideIcons.search, size: 20),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.md),
          Expanded(
            child: _CombinedRequestsView(
              status: _statusFilter,
              query: _query,
              date: _date,
              sort: _sort,
            ),
          ),
        ],
      ),
    );
  }
}

class _CombinedRequestsView extends ConsumerWidget {
  const _CombinedRequestsView({
    this.status,
    required this.query,
    this.date,
    required this.sort,
  });

  final CaregiverBookingStatus? status;
  final String query;
  final DateTime? date;
  final String sort;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final pendingAsync = ref.watch(_pendingProvider);
    final historyAsync = ref.watch(_historyProvider);

    if (pendingAsync.isLoading && historyAsync.isLoading) {
      return ListView(
        children: List.generate(
          4,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: Space.md),
            child: Skeleton(height: 120),
          ),
        ),
      );
    }

    if (pendingAsync.hasError && historyAsync.hasError) {
      return ErrorView(
        error: pendingAsync.error ?? historyAsync.error!,
        onRetry: () {
          ref.invalidate(_pendingProvider);
          ref.invalidate(_historyProvider);
        },
      );
    }

    final q = query.trim().toLowerCase();
    final dateKey = date == null ? null : _ymd(date!);

    // Filter pending items
    final pendingItems = (pendingAsync.value ?? []).where((it) {
      if (status != null && status != CaregiverBookingStatus.requested) {
        return false;
      }
      final qOk = q.isEmpty ||
          it.patient.name.toLowerCase().contains(q) ||
          it.booking.serviceType.name.toLowerCase().contains(q);
      final dateOk =
          dateKey == null || it.booking.startDate.startsWith(dateKey);
      return qOk && dateOk;
    }).toList();

    // Filter history items
    final historyItems = (historyAsync.value ?? []).where((it) {
      if (status != null && it.booking.status != status) {
        return false;
      }
      final qOk = q.isEmpty ||
          it.patient.name.toLowerCase().contains(q) ||
          it.booking.serviceType.name.toLowerCase().contains(q);
      final dateOk =
          dateKey == null || it.booking.startDate.startsWith(dateKey);
      return qOk && dateOk;
    }).toList();

    if (sort == 'oldest') {
      pendingItems.sort(
          (a, b) => a.booking.createdAt.compareTo(b.booking.createdAt));
      historyItems.sort(
          (a, b) => a.booking.updatedAt.compareTo(b.booking.updatedAt));
    } else {
      pendingItems.sort(
          (a, b) => b.booking.createdAt.compareTo(a.booking.createdAt));
      historyItems.sort(
          (a, b) => b.booking.updatedAt.compareTo(a.booking.updatedAt));
    }

    if (pendingItems.isEmpty && historyItems.isEmpty) {
      return Center(
        child: EmptyView(
          icon: LucideIcons.calendarClock,
          title: t('p4CgReq.noMatches'),
          text: t('p4CgReq.noMatchesText'),
        ),
      );
    }

    return RefreshIndicator(
      color: c.brand(700),
      onRefresh: () async {
        ref.invalidate(_pendingProvider);
        ref.invalidate(_historyProvider);
      },
      child: ListView(
        children: [
          if (pendingItems.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm, top: Space.xs),
              child: Row(
                children: [
                  AppText(
                    t('p4CgReq.tabPending'),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.bold,
                    color: c.brand(700),
                  ),
                  const SizedBox(width: Space.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: AppText(
                      '${pendingItems.length}',
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700),
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < pendingItems.length; i++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Entrance(
                  delay: Duration(milliseconds: 50 * (i.clamp(0, 5))),
                  child: _RequestCard(item: pendingItems[i]),
                ),
              ),
            ],
          ],
          if (historyItems.isNotEmpty) ...[
            if (pendingItems.isNotEmpty) const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm, top: Space.xs),
              child: AppText(
                t('p4CgReq.tabHistory'),
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.textMuted,
              ),
            ),
            for (var i = 0; i < historyItems.length; i++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm + 2),
                child: Entrance(
                  delay: Duration(milliseconds: 35 * (i.clamp(0, 8))),
                  child: _HistoryRow(item: historyItems[i]),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

({Color bg, Color fg, String label}) _bookingStatus(
    BuildContext ctx, Translate t, CaregiverBookingStatus s) {
  final c = ctx.care;
  switch (s) {
    case CaregiverBookingStatus.confirmed:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.confirmed')
      );
    case CaregiverBookingStatus.completed:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Caregiver.status.completed')
      );
    case CaregiverBookingStatus.declined:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.declined')
      );
    case CaregiverBookingStatus.cancelled:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.cancelled')
      );
    case CaregiverBookingStatus.requested:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.requested')
      );
  }
}

class _HistoryRow extends ConsumerWidget {
  const _HistoryRow({required this.item});
  final CaregiverBookingListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final b = item.booking;
    final st = _bookingStatus(context, t, b.status);
    return PremiumCard(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: st.bg,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(LucideIcons.userRound, size: 19, color: st.fg),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(item.patient.name,
                    weight: AppFontWeight.bold, maxLines: 1),
                const SizedBox(height: 2),
                AppText(
                    '${_service(t, b.serviceType)}  ·  ${_date(b.startDate)}',
                    variant: TypeVariant.small,
                    color: c.textMuted,
                    maxLines: 1),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                    color: st.bg,
                    borderRadius: BorderRadius.circular(Radii.pill)),
                child: AppText(st.label,
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: st.fg),
              ),
              const SizedBox(height: 4),
              AppText(_rupees(b.rateSnapshot),
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.semibold,
                  color: c.textMuted,
                  numeric: true),
            ],
          ),
        ],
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
      final detail = await ref
          .read(caregiverApiProvider)
          .acceptBooking(widget.item.booking.id);
      if (!mounted) return;
      AppToast.show(
          context, ref.read(translateProvider)('p4Caregiver.requests.accepted'));
      ref.invalidate(_pendingProvider);
      ref.invalidate(_historyProvider);
      // Route into the created visit when the backend returned one.
      final visitId =
          detail.visits.isNotEmpty ? detail.visits.first.id : null;
      if (visitId != null) context.push('/caregiver/visit/$visitId');
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
      setState(() => _accepting = false);
    }
  }

  Future<void> _openDeclineSheet() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _DeclineSheet(patientName: widget.item.patient.name),
    );
    if (reason == null || !mounted) return;
    await _decline(reason.isEmpty ? null : reason);
  }

  Future<void> _decline(String? reason) async {
    setState(() => _declining = true);
    try {
      await ref
          .read(caregiverApiProvider)
          .declineBooking(widget.item.booking.id, reason: reason);
      if (!mounted) return;
      AppToast.show(
          context, ref.read(translateProvider)('p4Caregiver.requests.declined'));
      ref.invalidate(_pendingProvider);
      ref.invalidate(_historyProvider);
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
    final deadline = DateTime.tryParse(b.respondBy);

    // "Urgent" once the respond-by deadline is inside two hours.
    final urgent = deadline != null &&
        deadline.difference(DateTime.now()).inMinutes <= 120;

    return Container(
      padding: const EdgeInsets.all(Space.md + 2),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 4),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top state chip + elapsed time / countdown (matching reference design)
          Row(
            children: [
              _StateChip(
                label: urgent
                    ? t('p4CgReq.urgent')
                    : t('p4CgReq.newRequest'),
                fg: urgent ? const Color(0xFFDC2626) : const Color(0xFF0369A1),
                bg: urgent ? const Color(0xFFFEE2E2) : const Color(0xFFE0F2FE),
              ),
              const Spacer(),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    urgent ? '15 min ago' : '2 min ago',
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                  ),
                  const SizedBox(width: 5),
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: urgent
                          ? const Color(0xFFEA580C)
                          : const Color(0xFF10B981),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          // Patient info row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  shape: BoxShape.circle,
                ),
                child: Avatar(name: patient.name, size: 48),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(
                      patient.name,
                      variant: TypeVariant.body,
                      weight: AppFontWeight.extrabold,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 2),
                    AppText(
                      _service(t, b.serviceType),
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 6),
                    // Location & Time row
                    Row(
                      children: [
                        Icon(LucideIcons.mapPin, size: 13, color: c.textMuted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: AppText(
                            widget.item.address.city.isNotEmpty
                                ? widget.item.address.city
                                : 'Lahore',
                            variant: TypeVariant.caption,
                            color: c.textMuted,
                            maxLines: 1,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(LucideIcons.clock, size: 13, color: c.textMuted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: AppText(
                            '${b.timeWindowStart} – ${b.timeWindowEnd}',
                            variant: TypeVariant.caption,
                            color: c.textMuted,
                            numeric: true,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.xs),
              AppText(
                _rupees(b.rateSnapshot),
                variant: TypeVariant.body,
                weight: AppFontWeight.extrabold,
                color: c.brand(700),
                numeric: true,
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          // Action buttons: "Decline" (secondary) + "Accept Request" (primary)
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Decline',
                  variant: ButtonVariant.secondary,
                  onPressed: _busy ? null : _openDeclineSheet,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppButton(
                  label: t('p4Caregiver.requests.accept'),
                  variant: ButtonVariant.primary,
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

/// Small state pill — "New Request" (mint) or "Urgent" (red).
class _StateChip extends StatelessWidget {
  const _StateChip(
      {required this.label, required this.fg, required this.bg});
  final String label;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: AppText(label,
          variant: TypeVariant.caption,
          weight: AppFontWeight.bold,
          color: fg),
    );
  }
}

/// A live chip that counts down to the request's respond-by deadline.
class _CountdownChip extends ConsumerStatefulWidget {
  const _CountdownChip({required this.deadline});
  final DateTime deadline;

  @override
  ConsumerState<_CountdownChip> createState() => _CountdownChipState();
}

class _CountdownChipState extends ConsumerState<_CountdownChip> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final remaining = widget.deadline.difference(DateTime.now());
    final expired = remaining.isNegative;

    final String label;
    if (expired) {
      label = t('p4CgReq.expired');
    } else {
      final h = remaining.inHours;
      final m = remaining.inMinutes % 60;
      final s = remaining.inSeconds % 60;
      label = h > 0
          ? t('p4CgReq.countdownHms', {'h': h, 'm': m})
          : t('p4CgReq.countdownMs', {'m': m, 's': s});
    }

    final fg = expired ? c.feedback('danger700') : c.feedback('warning700');
    final bg = expired ? c.dangerSoft : c.feedback('warning50');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(expired ? LucideIcons.timerOff : LucideIcons.timer,
              size: 13, color: fg),
          const SizedBox(width: 5),
          AppText(label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: fg,
              numeric: true),
        ],
      ),
    );
  }
}



/// Decline-reason bottom sheet: a set of reason chips plus an optional note.
/// Pops the composed reason string (empty when nothing was chosen).
class _DeclineSheet extends ConsumerStatefulWidget {
  const _DeclineSheet({required this.patientName});
  final String patientName;

  @override
  ConsumerState<_DeclineSheet> createState() => _DeclineSheetState();
}

class _DeclineSheetState extends ConsumerState<_DeclineSheet> {
  String? _selected;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final reasons = <({String key, String label})>[
      (key: 'tooFar', label: t('p4CgReq.reasonTooFar')),
      (key: 'notAvailable', label: t('p4CgReq.reasonNotAvailable')),
      (key: 'rateLow', label: t('p4CgReq.reasonRateLow')),
      (key: 'other', label: t('p4CgReq.reasonOther')),
    ];

    return Padding(
      padding: EdgeInsets.only(
        left: Space.lg,
        right: Space.lg,
        top: Space.md,
        bottom: MediaQuery.of(context).viewInsets.bottom + Space.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: c.borderStrong,
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: Space.lg),
          AppText(t('p4CgReq.declineTitle'),
              variant: TypeVariant.title, weight: AppFontWeight.bold),
          const SizedBox(height: 2),
          AppText(t('p4CgReq.declineSubtitle'),
              variant: TypeVariant.small, color: c.textMuted),
          const SizedBox(height: Space.lg),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final r in reasons)
                _ReasonChip(
                  label: r.label,
                  selected: _selected == r.key,
                  onTap: () => setState(
                      () => _selected = _selected == r.key ? null : r.key),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: t('p4CgReq.noteLabel'),
            hint: t('p4CgReq.noteHint'),
            controller: _note,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: Space.lg),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: t('p4CgReq.cancel'),
                  variant: ButtonVariant.secondary,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppButton(
                  label: t('p4CgReq.declineConfirm'),
                  variant: ButtonVariant.danger,
                  icon: LucideIcons.x,
                  onPressed: () {
                    final label = _selected == null
                        ? null
                        : reasons.firstWhere((r) => r.key == _selected).label;
                    final note = _note.text.trim();
                    final composed = [
                      ?label,
                      if (note.isNotEmpty) note,
                    ].join(' — ');
                    Navigator.of(context).pop(composed);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReasonChip extends StatelessWidget {
  const _ReasonChip(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? c.brand(600) : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? c.brand(600) : c.border),
        ),
        child: AppText(label,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: selected
                ? (c.isDark ? c.brand(950) : Colors.white)
                : c.text),
      ),
    );
  }
}


