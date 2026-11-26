import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/env.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/avatar_photo_editor.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../../shared/widgets/document_viewer_sheet.dart';
import '../../calling/call_controller.dart';
import '../data/customer_providers.dart';
import '../domain/booking.dart';
import '../domain/payment.dart';
import '../domain/refs.dart';
import '../domain/review.dart';
import '../domain/visit.dart';
import 'caregiver_profile_screen.dart' show caregiverProfileProvider;
import 'payments_screen.dart' show customerPaymentsProvider;
import 'visit_detail_screen.dart'
    show
        visitDetailProvider,
        visitMedicalOrdersProvider,
        VisitOnTheWaySection,
        VisitStepTracker,
        VisitPaymentPanel,
        VisitNoteCard,
        VisitReviewCard,
        VisitMedicalOrders,
        VisitMutedCard,
        showVisitStarPicker,
        showVisitConcernSheet,
        showVisitSafetySheet;

/// Time windows offered when rescheduling a visit (mirrors book_screen).
const _rescheduleSlots = [
  (nameKey: 'morning', start: '09:00', end: '11:00', icon: LucideIcons.sunrise),
  (nameKey: 'midday', start: '11:00', end: '13:00', icon: LucideIcons.sun),
  (nameKey: 'afternoon', start: '14:00', end: '16:00', icon: LucideIcons.sun),
  (nameKey: 'evening', start: '17:00', end: '19:00', icon: LucideIcons.moon),
];

/// GET /customer/bookings/:id, keyed by booking id.
final bookingDetailProvider =
    FutureProvider.autoDispose.family<BookingDetail, String>((ref, id) {
  return ref.watch(customerApiProvider).getBooking(id);
});

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _weekdayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _serviceLabel(Translate t, String s) => switch (s) {
      'NURSING' => t('p4Customer.bookingDetail.service.nursing'),
      'PHYSIOTHERAPY' => t('p4Customer.bookingDetail.service.physiotherapy'),
      'POST_SURGERY_CARE' => t('p4Customer.bookingDetail.service.postSurgery'),
      'ELDERLY_CARE' => t('p4Customer.bookingDetail.service.elderly'),
      'DOCTOR' => t('p4Customer.bookingDetail.service.doctor'),
      _ => s,
    };

String _specialtyLabel(Translate t, String s) => switch (s) {
      'NURSING' => t('p4Customer.bookingDetail.role.nurse'),
      'PHYSIOTHERAPY' => t('p4Customer.bookingDetail.role.physiotherapist'),
      'POST_SURGERY_CARE' => t('p4Customer.bookingDetail.role.postSurgery'),
      'ELDERLY_CARE' => t('p4Customer.bookingDetail.role.elderly'),
      'DOCTOR' => t('p4Customer.bookingDetail.role.doctor'),
      _ => s,
    };

String _fmtDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

String _fmtTime(String hhmm) => formatTime12(hhmm);

/// Opens the device maps app pointed at [lat],[lng].
Future<void> _openMaps(
    BuildContext context, Translate t, String lat, String lng) async {
  final la = double.tryParse(lat);
  final ln = double.tryParse(lng);
  if (la == null || ln == null || (la == 0 && ln == 0)) {
    AppToast.show(context, t('p4Pay.bookingDetail.noLocation'), error: true);
    return;
  }
  final uri =
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$la,$ln');
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      AppToast.show(context, t('p4Pay.bookingDetail.mapsError'), error: true);
    }
  } catch (_) {
    if (context.mounted) {
      AppToast.show(context, t('p4Pay.bookingDetail.mapsError'), error: true);
    }
  }
}

({Color bg, Color fg, String label}) _bookingStatus(
    BuildContext ctx, Translate t, String s) {
  final c = ctx.care;
  switch (s) {
    case 'CONFIRMED':
      return (bg: c.surfaceMuted, fg: c.textMuted, label: t('p4Customer.bookingDetail.bookingStatus.confirmed'));
    case 'COMPLETED':
      return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: t('p4Customer.bookingDetail.bookingStatus.completed'));
    case 'CANCELLED':
      return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: t('p4Customer.bookingDetail.bookingStatus.cancelled'));
    case 'DECLINED':
      return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: t('p4Customer.bookingDetail.bookingStatus.declined'));
    default:
      return (bg: c.surfaceMuted, fg: c.textMuted, label: t('p4Customer.bookingDetail.bookingStatus.requested'));
  }
}

({Color bg, Color fg, String label}) _visitStatus(
    BuildContext ctx, Translate t, String s) {
  final c = ctx.care;
  switch (s) {
    case 'COMPLETED':
    case 'CHECKED_OUT':
      return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: t('p4Customer.bookingDetail.visitStatus.completed'));
    case 'IN_PROGRESS':
      return (bg: c.brand(50), fg: c.brand(700), label: t('p4Customer.bookingDetail.visitStatus.inProgress'));
    case 'CHECKED_IN':
      return (bg: c.brand(50), fg: c.brand(700), label: t('p4Customer.bookingDetail.visitStatus.checkedIn'));
    case 'EN_ROUTE':
      return (bg: c.accent(50), fg: c.accent(700), label: t('p4Customer.bookingDetail.visitStatus.enRoute'));
    case 'CONFIRMED':
      return (bg: c.surfaceMuted, fg: c.textMuted, label: t('p4Customer.bookingDetail.visitStatus.confirmed'));
    case 'CANCELLED':
    case 'DECLINED':
      return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: t('p4Customer.bookingDetail.visitStatus.cancelled'));
    default:
      return (bg: c.surfaceMuted, fg: c.textMuted, label: t('p4Customer.bookingDetail.visitStatus.requested'));
  }
}

/// Full detail for a single booking: the service summary, schedule, patient,
/// address, assigned caregiver, scheduled visits and uploaded prescriptions,
/// with cancel / reschedule actions. Ported from RN `BookingDetailScreen`.
class BookingDetailScreen extends ConsumerStatefulWidget {
  const BookingDetailScreen({
    super.key,
    required this.bookingId,
    this.onChanged,
    this.onOpenVisit,
  });

  final String bookingId;

  /// Called after the booking is mutated (e.g. cancelled), so the caller can
  /// refresh its own list.
  final VoidCallback? onChanged;

  /// Open a visit's detail screen.
  final ValueChanged<String>? onOpenVisit;

  @override
  ConsumerState<BookingDetailScreen> createState() =>
      _BookingDetailScreenState();
}

enum _BookingTab { overview, details, records }

class _BookingDetailScreenState extends ConsumerState<BookingDetailScreen> {
  bool _cancelling = false;
  bool _rating = false;
  String? _selectedVisitId;
  _BookingTab _tab = _BookingTab.overview;

  Visit? _pickVisit(List<Visit> visits) {
    if (visits.isEmpty) return null;
    if (_selectedVisitId != null) {
      for (final v in visits) {
        if (v.id == _selectedVisitId) return v;
      }
    }
    const live = {'IN_PROGRESS', 'CHECKED_IN', 'EN_ROUTE'};
    for (final v in visits) {
      if (live.contains(v.status)) return v;
    }
    for (final v in visits) {
      if (v.status == 'CONFIRMED' || v.status == 'REQUESTED') return v;
    }
    return visits.first;
  }

  String _displayStatus(Booking b, List<Visit> visits) {
    if (b.status != 'CONFIRMED') return b.status;
    final live =
        visits.where((v) => v.status != 'CANCELLED' && v.status != 'DECLINED');
    return live.isNotEmpty && live.every((v) => v.status == 'COMPLETED')
        ? 'COMPLETED'
        : b.status;
  }

  void _call(String visitId, CaregiverRef caregiver) {
    final t = ref.read(translateProvider);
    final peer = (caregiver.fullName ?? '').trim().isNotEmpty
        ? caregiver.fullName!.trim()
        : t('p4Customer.visitDetail.caregiverPeer');
    ref.read(callControllerProvider.notifier).startCall(visitId, peerName: peer);
  }

  Future<void> _rateVisit(String visitId) async {
    final t = ref.read(translateProvider);
    final result = await showVisitStarPicker(context, t);
    if (result == null) return;
    setState(() => _rating = true);
    try {
      await ref.read(customerApiProvider).reviewVisit(
            visitId,
            ReviewInput(
              rating: result.rating,
              comment: result.comment.isEmpty ? null : result.comment,
            ),
          );
      if (!mounted) return;
      ref.invalidate(visitDetailProvider(visitId));
      ref.invalidate(bookingDetailProvider(widget.bookingId));
      AppToast.show(context, t('p4Customer.visitDetail.thanksReview'));
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _rating = false);
    }
  }

  Future<void> _cancel() async {
    final t = ref.read(translateProvider);
    final reason = await showAppSheet<String>(
      context: context,
      title: t('p4Customer.bookingDetail.cancelTitle'),
      subtitle: t('p4Customer.bookingDetail.cancelBody'),
      body: (_) => const _CancelSheet(),
    );
    if (reason == null) return;

    setState(() => _cancelling = true);
    try {
      await ref.read(customerApiProvider).cancelBooking(widget.bookingId,
          reason: reason.isEmpty ? null : reason);
      if (!mounted) return;
      ref.invalidate(bookingDetailProvider(widget.bookingId));
      ref.invalidate(customerBookingsProvider);
      AppToast.show(context, t('p4Customer.bookingDetail.cancelled'));
      widget.onChanged?.call();
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  /// Push the chat thread with the assigned caregiver (route already exists).
  void _message(CaregiverRef caregiver) {
    context.push('/chat/thread/${caregiver.userId}',
        extra: caregiver.fullName);
  }

  Future<void> _reschedule(BookingDetail detail) async {
    final reschedulable = detail.visits
        .where((v) => v.status == 'REQUESTED' || v.status == 'CONFIRMED')
        .toList();
    if (reschedulable.isEmpty) {
      AppToast.show(
          context, ref.read(translateProvider)('p4Customer.bookingDetail.noVisitToReschedule'),
          error: true);
      return;
    }
    final t = ref.read(translateProvider);
    await showAppSheet<void>(
      context: context,
      title: t('p4Customer.bookingDetail.rescheduleTitle'),
      subtitle: t('p4Customer.bookingDetail.rescheduleSubtitle'),
      body: (_) => _RescheduleSheet(
        bookingId: widget.bookingId,
        visits: reschedulable,
        onDone: widget.onChanged,
      ),
    );
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/customer');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(bookingDetailProvider(widget.bookingId));
    final canPop = context.canPop();
    final loaded = async.value;
    final activeVisit = loaded == null ? null : _pickVisit(loaded.visits);
    final canInteractVisit = activeVisit != null &&
        activeVisit.status != 'CANCELLED' &&
        activeVisit.status != 'DECLINED';

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/customer');
      },
      child: AppScreen(
        title: t('p4Customer.bookingDetail.title'),
        showBack: true,
        onBack: _goBack,
        scroll: false,
        padding: EdgeInsets.zero,
        trailing: canInteractVisit
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: t('p4Customer.visitDetail.callCaregiver'),
                    onPressed: () => _call(activeVisit.id, loaded!.caregiver),
                    icon: Icon(LucideIcons.phone, color: context.care.primaryText),
                  ),
                  IconButton(
                    tooltip: t('p4Customer.visitDetail.safetyTooltip'),
                    onPressed: () =>
                        showVisitSafetySheet(context, activeVisit.id),
                    icon: Icon(LucideIcons.siren, color: context.care.danger),
                  ),
                ],
              )
            : null,
        child: async.when(
          loading: () => const _DetailSkeleton(),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () =>
                ref.invalidate(bookingDetailProvider(widget.bookingId)),
          ),
          data: (detail) => _content(context, detail),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, BookingDetail detail) {
    final t = ref.watch(translateProvider);
    final b = detail.booking;
    final shownStatus = _displayStatus(b, detail.visits);
    // Exact parity with web `hasCancellableVisits`: customer can cancel or
    // reschedule while booking is REQUESTED or CONFIRMED and at least one visit
    // has not started yet.
    final canCancel = (b.status == 'REQUESTED' || b.status == 'CONFIRMED') &&
        detail.visits
            .any((v) => v.status == 'REQUESTED' || v.status == 'CONFIRMED');
    final activeVisit = _pickVisit(detail.visits);
    final canInteractVisit = activeVisit != null &&
        activeVisit.status != 'CANCELLED' &&
        activeVisit.status != 'DECLINED';

    // Per-visit payment status, so each visit can show paid / pending / due.
    final payments = ref.watch(customerPaymentsProvider).maybeWhen(
          data: (list) => list,
          orElse: () => const <CustomerPaymentWithVisit>[],
        );
    final payByVisit = <String, String>{};
    for (final e in payments) {
      final vid = e.payment.visitId;
      // Prefer a settled/pending row over a failed one.
      final prev = payByVisit[vid];
      if (prev == null || prev == 'FAILED') {
        payByVisit[vid] = e.payment.status;
      }
    }
    String? payStatus(Visit v) {
      final s = payByVisit[v.id];
      if (s != null) return s;
      return v.status == 'COMPLETED' ? 'DUE' : null;
    }

    final dueCount = detail.visits.where((v) => payStatus(v) == 'DUE').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              Space.lg, Space.md, Space.lg, Space.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SummaryCard(t: t, booking: b, displayStatus: shownStatus),
              const SizedBox(height: Space.md),
              Segmented<_BookingTab>(
                value: _tab,
                onChanged: (v) => setState(() => _tab = v),
                options: [
                  SegmentOption(
                      _BookingTab.overview, t('p4Customer.bookingDetail.tabs.overview')),
                  SegmentOption(
                      _BookingTab.details, t('p4Customer.bookingDetail.tabs.details')),
                  SegmentOption(
                      _BookingTab.records, t('p4Customer.bookingDetail.tabs.records')),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: context.care.brand(700),
            onRefresh: () async {
              ref.invalidate(bookingDetailProvider(widget.bookingId));
              if (activeVisit != null) {
                ref.invalidate(visitDetailProvider(activeVisit.id));
              }
              await ref
                  .read(bookingDetailProvider(widget.bookingId).future)
                  .catchError((_) => detail);
            },
            child: ListView(
              key: ValueKey(_tab),
              padding: const EdgeInsets.fromLTRB(
                  Space.lg, Space.sm, Space.lg, Space.xxl),
              children: [
                if (_tab == _BookingTab.overview) ...[
                  if (b.status == 'REQUESTED') ...[
                    _WaitingBanner(t: t, respondBy: b.respondBy),
                    const SizedBox(height: Space.lg),
                  ],
                  if (b.status == 'DECLINED') ...[
                    _NoticeCard(text: t('p4Pay.bookingDetail.declined')),
                    const SizedBox(height: Space.lg),
                  ],
                  if (dueCount > 0) ...[
                    _DueBanner(t: t, count: dueCount),
                    const SizedBox(height: Space.lg),
                  ],
                  if (b.status == 'CANCELLED' &&
                      (b.cancelReason ?? '').isNotEmpty) ...[
                    _NoticeCard(
                        text: t('p4Customer.bookingDetail.reason',
                            {'reason': b.cancelReason ?? ''})),
                    const SizedBox(height: Space.lg),
                  ],
                  if (detail.visits.length > 1) ...[
                    _Section(
                      title: t('p4Customer.bookingDetail.visits',
                          {'n': detail.visits.length}),
                      child: _VisitPickerStrip(
                        t: t,
                        visits: detail.visits,
                        selectedId: activeVisit?.id,
                        payStatus: payStatus,
                        onSelect: (id) =>
                            setState(() => _selectedVisitId = id),
                      ),
                    ),
                    const SizedBox(height: Space.lg),
                  ],
                  if (activeVisit != null) ...[
                    _OverviewVisitSection(
                      t: t,
                      bookingDetail: detail,
                      visit: activeVisit,
                      ratingBusy: _rating,
                      onRate: () => _rateVisit(activeVisit.id),
                    ),
                    const SizedBox(height: Space.lg),
                  ],
                  _Section(
                    title: t('p4Customer.bookingDetail.caregiver'),
                    child: _CaregiverCard(
                      t: t,
                      caregiver: detail.caregiver,
                      onMessage: () => _message(detail.caregiver),
                      onCall: canInteractVisit
                          ? () => _call(activeVisit.id, detail.caregiver)
                          : null,
                    ),
                  ),
                  if (canCancel) ...[
                    const SizedBox(height: Space.xl),
                    AppButton(
                      label: t('p4Customer.bookingDetail.reschedule'),
                      variant: ButtonVariant.secondary,
                      icon: LucideIcons.calendar,
                      block: true,
                      onPressed: _cancelling ? null : () => _reschedule(detail),
                    ),
                    const SizedBox(height: Space.md),
                    AppButton(
                      label: t('p4Customer.bookingDetail.cancelBooking'),
                      variant: ButtonVariant.dangerOutline,
                      icon: LucideIcons.x,
                      block: true,
                      loading: _cancelling,
                      onPressed: _cancelling ? null : _cancel,
                    ),
                  ],
                ] else if (_tab == _BookingTab.details) ...[
                  _Section(
                    title: t('p4Customer.bookingDetail.schedule'),
                    child: _InfoCard(rows: [
                      _InfoRow(
                        icon: LucideIcons.calendar,
                        label: t('p4Customer.bookingDetail.dates'),
                        value: b.startDate == b.endDate
                            ? _fmtDate(b.startDate)
                            : '${_fmtDate(b.startDate)} – ${_fmtDate(b.endDate)}',
                      ),
                      _InfoRow(
                        icon: LucideIcons.clock,
                        label: t('p4Customer.bookingDetail.timeWindow'),
                        value:
                            '${_fmtTime(b.timeWindowStart)} – ${_fmtTime(b.timeWindowEnd)}',
                      ),
                      _InfoRow(
                        icon: LucideIcons.repeat,
                        label: t('p4Customer.bookingDetail.type'),
                        value: b.type == 'RECURRING'
                            ? t('p4Customer.bookingDetail.recurring')
                            : t('p4Customer.bookingDetail.singleVisit'),
                      ),
                      if (b.recurrenceRule != null)
                        _InfoRow(
                          icon: LucideIcons.calendarDays,
                          label: t('p4Customer.bookingDetail.days'),
                          value: b.recurrenceRule!.weekdays
                              .map((d) => _weekdayNames[(d - 1).clamp(0, 6)])
                              .join(', '),
                        ),
                    ]),
                  ),
                  const SizedBox(height: Space.lg),
                  _Section(
                    title: t('p4Customer.bookingDetail.patient'),
                    child: _PatientCard(t: t, patient: detail.patient),
                  ),
                  const SizedBox(height: Space.lg),
                  _Section(
                    title: t('p4Customer.bookingDetail.address'),
                    child: _AddressCard(
                      t: t,
                      label: detail.address.label,
                      line: detail.address.addressLine,
                      city: detail.address.city,
                      lat: detail.address.latitude,
                      lng: detail.address.longitude,
                    ),
                  ),
                  if (canInteractVisit) ...[
                    const SizedBox(height: Space.xl),
                    AppButton(
                      label: t('p4Pay.concern.report'),
                      variant: ButtonVariant.secondary,
                      icon: LucideIcons.flag,
                      block: true,
                      onPressed: () =>
                          showVisitConcernSheet(context, activeVisit.id),
                    ),
                  ],
                ] else ...[
                  _RecordsTabSection(
                    t: t,
                    bookingDetail: detail,
                    visit: activeVisit,
                  ),
                ],
                SizedBox(height: MediaQuery.of(context).padding.bottom),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard(
      {required this.t, required this.booking, required this.displayStatus});
  final Translate t;
  final Booking booking;
  final String displayStatus;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final st = _bookingStatus(context, t, displayStatus);
    final total = (booking.rateSnapshot - booking.discountAmount).clamp(0, 1 << 31);
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark ? Colors.black.withValues(alpha: 0.3) : c.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child:
                    Icon(LucideIcons.stethoscope, color: c.brand(700), size: 20),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: AppText(_serviceLabel(t, booking.serviceType),
                    variant: TypeVariant.lead,
                    weight: AppFontWeight.extrabold,
                    maxLines: 2),
              ),
              const SizedBox(width: Space.sm),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: st.bg,
                    borderRadius: BorderRadius.circular(Radii.pill)),
                child: AppText(st.label,
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: st.fg),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Divider(height: 1, thickness: 1, color: c.border),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: AppText(t('p4Customer.bookingDetail.total'),
                    variant: TypeVariant.small, color: c.textMuted),
              ),
              AppText('Rs ${(total / 100).round()}',
                  variant: TypeVariant.title,
                  weight: AppFontWeight.extrabold,
                  color: c.brand(700),
                  numeric: true),
            ],
          ),
          if (booking.discountAmount > 0) ...[
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: AppText(t('p4Customer.bookingDetail.discountApplied'),
                      variant: TypeVariant.caption, color: c.textMuted),
                ),
                AppText('– Rs ${(booking.discountAmount / 100).round()}',
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.semibold,
                    color: c.feedback('success700'),
                    numeric: true),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: AppText(title,
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              color: c.text,
              maxLines: 1),
        ),
        child,
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.rows});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark ? Colors.black.withValues(alpha: 0.3) : c.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          // Mint icon chip — the warmth in these otherwise plain rows.
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, size: 20, color: c.brand(700)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(label,
                    variant: TypeVariant.small,
                    color: c.textMuted,
                    maxLines: 1),
                const SizedBox(height: 1),
                AppText(value,
                    variant: TypeVariant.body,
                    weight: AppFontWeight.bold,
                    maxLines: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PatientCard extends StatelessWidget {
  const _PatientCard({required this.t, required this.patient});
  final Translate t;
  final PatientRef patient;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final rel = patient.relationship;
    return _Tile(
      leading: Icon(LucideIcons.user, color: c.brand(700), size: 22),
      title: patient.name.isEmpty
          ? t('p4Customer.bookingDetail.patientFallback')
          : patient.name,
      subtitle: rel == null || rel.isEmpty
          ? null
          : (rel == 'SELF'
              ? t('p4Customer.bookingDetail.yourself')
              : t('p4Customer.bookingDetail.familyMember')),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.t,
    required this.label,
    required this.line,
    required this.city,
    required this.lat,
    required this.lng,
  });
  final Translate t;
  final String? label;
  final String line;
  final String city;
  final String lat;
  final String lng;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final heading = (label != null && label!.isNotEmpty) ? label! : city;
    final sub = line.isEmpty ? city : '$line, $city';
    final la = double.tryParse(lat);
    final ln = double.tryParse(lng);
    final hasLoc = la != null && ln != null && !(la == 0 && ln == 0);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark ? Colors.black.withValues(alpha: 0.3) : c.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.md)),
                  child: Icon(LucideIcons.mapPin, color: c.brand(700), size: 22),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(heading,
                          weight: AppFontWeight.bold, maxLines: 1),
                      const SizedBox(height: 2),
                      AppText(sub,
                          variant: TypeVariant.small,
                          color: c.textMuted,
                          maxLines: 2),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (hasLoc) ...[
            // A map tile duplicated the address line above and the native
            // "Open in maps" action below; keep only the actionable link.
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
              child: AppButton(
                label: t('p4Pay.bookingDetail.openInMaps'),
                variant: ButtonVariant.secondary,
                icon: LucideIcons.navigation,
                block: true,
                onPressed: () => _openMaps(context, t, lat, lng),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CaregiverCard extends ConsumerWidget {
  const _CaregiverCard({
    required this.t,
    required this.caregiver,
    required this.onMessage,
    this.onCall,
  });
  final Translate t;
  final CaregiverRef caregiver;
  final VoidCallback onMessage;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final name = (caregiver.fullName ?? '').isNotEmpty
        ? caregiver.fullName!
        : _specialtyLabel(t, caregiver.specialty);
    final avg = caregiver.ratingAverage;
    final count = caregiver.ratingCount ?? 0;
    // Three sources, newest first:
    // 1. booking payload (new backend), 2. public caregiver profile (legacy
    // profile-key uploads), 3. the long-standing public user-avatar route,
    // which serves the mirrored User.photoKey even on older deployments.
    final publicPhoto = ref.watch(caregiverProfileProvider(caregiver.id)).value?.caregiver.photoUrl;
    final resolvedPhoto = (caregiver.photoUrl ?? '').isNotEmpty
        ? caregiver.photoUrl
        : ((publicPhoto ?? '').isNotEmpty
            ? publicPhoto
            : null);
    final avatarUrl = resolvedPhoto ??
        '${Env.apiBaseUrl}/customer/${caregiver.userId}/photo';
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark ? Colors.black.withValues(alpha: 0.3) : c.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: resolvedPhoto == null
                    ? null
                    : () => openAvatarViewer(context,
                        photoUrl: resolvedPhoto, name: name),
                child: Avatar(name: name, photoUrl: avatarUrl, size: 48),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(name, weight: AppFontWeight.bold, maxLines: 1),
                    const SizedBox(height: 2),
                    AppText(_specialtyLabel(t, caregiver.specialty),
                        variant: TypeVariant.small, color: c.textMuted),
                    if (avg != null && count > 0) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.star_rounded,
                              size: 16, color: c.accent(500)),
                          const SizedBox(width: 4),
                          AppText(
                            '${avg.toStringAsFixed(1)} · ${t('p4Pay.bookingDetail.reviews', {'n': count})}',
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.semibold,
                            color: c.textMuted,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          if (onCall != null)
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: t('p4Customer.visitDetail.callCaregiver'),
                    variant: ButtonVariant.secondary,
                    icon: LucideIcons.phone,
                    onPressed: onCall,
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: AppButton(
                    label: t('p4Customer.visitDetail.messageCaregiver'),
                    icon: LucideIcons.messageCircle,
                    onPressed: onMessage,
                  ),
                ),
              ],
            )
          else
            AppButton(
              label: t('p4Pay.bookingDetail.messageCaregiver'),
              icon: LucideIcons.messageCircle,
              block: true,
              onPressed: onMessage,
            ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.leading, required this.title, this.subtitle});
  final Widget leading;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark ? Colors.black.withValues(alpha: 0.3) : c.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md)),
            child: leading,
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(title, weight: AppFontWeight.bold, maxLines: 1),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  AppText(subtitle!,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 2),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal visit switcher shown for recurring bookings so the customer can
/// inspect any visit's tracker, map, payment, notes and orders in place.
class _VisitPickerStrip extends StatelessWidget {
  const _VisitPickerStrip({
    required this.t,
    required this.visits,
    required this.selectedId,
    required this.payStatus,
    required this.onSelect,
  });

  final Translate t;
  final List<Visit> visits;
  final String? selectedId;
  final String? Function(Visit) payStatus;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < visits.length; i++) ...[
            if (i > 0) const SizedBox(width: Space.sm),
            Builder(builder: (ctx) {
              final v = visits[i];
              final selected = v.id == selectedId;
              final st = _visitStatus(ctx, t, v.status);
              final pay = payStatus(v);
              return PressScale(
                onTap: () => onSelect(v.id),
                scale: 0.97,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected ? c.brand(700) : c.surface,
                    borderRadius: BorderRadius.circular(Radii.card),
                    border: Border.all(
                      color: selected ? c.brand(700) : c.border,
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        _fmtDate(v.scheduledDate),
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold,
                        color: selected ? Colors.white : c.text,
                      ),
                      const SizedBox(height: 2),
                      AppText(
                        pay == 'DUE'
                            ? '${st.label} · ${t('p4Pay.bookingDetail.pay.due')}'
                            : st.label,
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.semibold,
                        color: selected
                            ? Colors.white.withValues(alpha: 0.88)
                            : st.fg,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

/// Renders the Overview tab's live visit experience: map/ETA, status tracker,
/// payment panel, and review prompt/card.
class _OverviewVisitSection extends ConsumerWidget {
  const _OverviewVisitSection({
    required this.t,
    required this.bookingDetail,
    required this.visit,
    required this.ratingBusy,
    required this.onRate,
  });

  final Translate t;
  final BookingDetail bookingDetail;
  final Visit visit;
  final bool ratingBusy;
  final VoidCallback onRate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visitAsync = ref.watch(visitDetailProvider(visit.id));
    final addr = bookingDetail.address;
    final lat = double.tryParse(addr.latitude);
    final lng = double.tryParse(addr.longitude);
    final hasCoords = lat != null && lng != null && !(lat == 0 && lng == 0);

    return visitAsync.when(
      loading: () => const Column(
        children: [
          Skeleton(height: 180),
          SizedBox(height: Space.md),
          Skeleton(height: 110),
        ],
      ),
      error: (_, _) => _Section(
        title: t('p4Customer.visitDetail.statusTitle'),
        child: VisitStepTracker(t: t, visit: visit, history: const []),
      ),
      data: (vd) {
        final v = vd.visit;
        final completed = v.status == 'COMPLETED';
        final cancelled = v.status == 'CANCELLED' || v.status == 'DECLINED';
        final onTheWay = v.status == 'EN_ROUTE' || v.status == 'CHECKED_IN';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (onTheWay && hasCoords) ...[
              VisitOnTheWaySection(
                visitId: v.id,
                status: v.status,
                addrLat: lat,
                addrLng: lng,
              ),
              const SizedBox(height: Space.lg),
            ],
            if (cancelled)
              _NoticeCard(text: t('p4Customer.visitDetail.cancelledNotice'))
            else
              _Section(
                title: t('p4Customer.visitDetail.statusTitle'),
                child: VisitStepTracker(
                    t: t, visit: v, history: vd.statusHistory),
              ),
            if (!cancelled) ...[
              const SizedBox(height: Space.lg),
              _Section(
                title: t('p4Pay.pay.title'),
                child: VisitPaymentPanel(visitId: v.id, detail: vd),
              ),
            ],
            if (completed) ...[
              const SizedBox(height: Space.lg),
              _Section(
                title: t('p4Customer.visitDetail.yourReview'),
                child: vd.review != null
                    ? VisitReviewCard(review: vd.review!)
                    : Column(
                        children: [
                          VisitMutedCard(
                            icon: LucideIcons.star,
                            text: t('p4Customer.visitDetail.reviewPrompt'),
                          ),
                          const SizedBox(height: Space.md),
                          AppButton(
                            label: t('p4Customer.visitDetail.rateVisit'),
                            icon: LucideIcons.star,
                            block: true,
                            loading: ratingBusy,
                            onPressed: ratingBusy ? null : onRate,
                          ),
                        ],
                      ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Renders the Records tab: clinical visit notes, doctor's medical orders,
/// and uploaded prescriptions (with an empty state when none exist yet).
class _RecordsTabSection extends ConsumerWidget {
  const _RecordsTabSection({
    required this.t,
    required this.bookingDetail,
    required this.visit,
  });

  final Translate t;
  final BookingDetail bookingDetail;
  final Visit? visit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visitDetail =
        visit == null ? null : ref.watch(visitDetailProvider(visit!.id)).value;
    final publicCg = ref
        .watch(caregiverProfileProvider(bookingDetail.booking.caregiverId))
        .value;
    final hasNote = visitDetail?.note != null;
    final hasOrders = visit != null &&
        (ref.watch(visitMedicalOrdersProvider(visit!.id)).value?.isNotEmpty ??
            false);
    final hasPrescriptions = bookingDetail.prescriptions.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasNote) ...[
          _Section(
            title: t('p4Customer.visitDetail.visitNotes'),
            child: VisitNoteCard(
              summary: visitDetail!.note!.summary,
              submittedAt: visitDetail.note!.submittedAt,
            ),
          ),
          const SizedBox(height: Space.lg),
        ],
        if (visit != null)
          VisitMedicalOrders(
            t: t,
            visitId: visit!.id,
            doctorName: bookingDetail.caregiver.fullName ?? '',
            doctorLicense: publicCg?.licenseNumber ?? '',
            patientName: bookingDetail.patient.name,
          ),
        if (hasPrescriptions) ...[
          const SizedBox(height: Space.lg),
          _Section(
            title: t('p4Customer.bookingDetail.prescriptions',
                {'n': bookingDetail.prescriptions.length}),
            child: Column(
              children: [
                for (var i = 0; i < bookingDetail.prescriptions.length; i++) ...[
                  if (i > 0) const SizedBox(height: Space.sm),
                  _PrescriptionTile(
                    t: t,
                    doc: bookingDetail.prescriptions[i],
                    bookingId: bookingDetail.booking.id,
                  ),
                ],
              ],
            ),
          ),
        ],
        if (!hasNote && !hasOrders && !hasPrescriptions)
          Padding(
            padding: const EdgeInsets.only(top: Space.lg),
            child: EmptyView(
              icon: LucideIcons.fileText,
              title: t('p4Customer.bookingDetail.recordsEmptyTitle'),
              text: t('p4Customer.bookingDetail.recordsEmptyText'),
            ),
          ),
      ],
    );
  }
}

class _PrescriptionTile extends ConsumerWidget {
  const _PrescriptionTile({
    required this.t,
    required this.doc,
    required this.bookingId,
  });
  final Translate t;
  final PrescriptionSummary doc;
  final String bookingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final kb = (doc.sizeBytes / 1024).round();
    return PressScale(
      onTap: () async {
        try {
          final urlObj = await ref
              .read(customerApiProvider)
              .prescriptionUrl(bookingId, doc.id);
          if (context.mounted) {
            await DocumentViewerSheet.show(
              context: context,
              title: t('p4Customer.bookingDetail.prescription'),
              subtitle: 'Booking ID: $bookingId',
              fileUrl: urlObj.url,
              isPdf: urlObj.mimeType.contains('pdf') ||
                  urlObj.url.endsWith('.pdf'),
            );
          }
        } catch (_) {
          if (context.mounted) {
            AppToast.show(context, 'Unable to load prescription');
          }
        }
      },
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md)),
              child: Icon(LucideIcons.fileText, color: c.brand(700), size: 20),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(t('p4Customer.bookingDetail.prescription'),
                      variant: TypeVariant.body,
                      weight: AppFontWeight.bold,
                      maxLines: 1),
                  const SizedBox(height: 2),
                  AppText('${_fmtDate(doc.createdAt)} · $kb KB',
                      variant: TypeVariant.caption, color: c.textMuted, maxLines: 1),
                ],
              ),
            ),
            Icon(LucideIcons.arrowUpRight, size: 18, color: c.brand(600)),
          ],
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.dangerSoft,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.feedback('danger200')),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.info, color: c.feedback('danger700'), size: 20),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(text,
                variant: TypeVariant.small, color: c.feedback('danger700')),
          ),
        ],
      ),
    );
  }
}



class _WaitingBanner extends StatelessWidget {
  const _WaitingBanner({required this.t, required this.respondBy});
  final Translate t;
  final String respondBy;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final by = DateTime.tryParse(respondBy)?.toLocal();
    final byText = by == null
        ? null
        : '${by.day} ${_months[by.month - 1]}, ${formatDateTimeTime12(by)}';
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.accent(50),
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.accent(200)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: c.accent(100),
                borderRadius: BorderRadius.circular(Radii.md)),
            child: Icon(LucideIcons.hourglass, color: c.accent(700), size: 20),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4Pay.bookingDetail.waitingTitle'),
                    weight: AppFontWeight.bold, color: c.accent(700)),
                const SizedBox(height: 2),
                AppText(
                  byText == null
                      ? t('p4Pay.bookingDetail.waitingBody')
                      : t('p4Pay.bookingDetail.waitingBy', {'time': byText}),
                  variant: TypeVariant.small,
                  color: c.accent(600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DueBanner extends StatelessWidget {
  const _DueBanner({required this.t, required this.count});
  final Translate t;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.dangerSoft,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.feedback('danger200')),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.wallet, color: c.feedback('danger700'), size: 20),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(
              t('p4Pay.bookingDetail.paymentDue', {'n': count}),
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.feedback('danger700'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The body of the cancel sheet (the grab handle, title and subtitle come from
/// [showAppSheet]): an optional reason, then confirm. Returns the reason string
/// (possibly empty) when confirmed, or null when dismissed.
class _CancelSheet extends ConsumerStatefulWidget {
  const _CancelSheet();

  @override
  ConsumerState<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends ConsumerState<_CancelSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: t('p4Pay.bookingDetail.cancelReason'),
          hint: t('p4Pay.bookingDetail.cancelReasonHint'),
          controller: _reason,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: Space.lg),
        // Secondary "keep" + destructive "cancel", the app's confirmation pair.
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('p4Customer.bookingDetail.keepBooking'),
                variant: ButtonVariant.secondary,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: t('p4Customer.bookingDetail.cancelBooking'),
                variant: ButtonVariant.danger,
                icon: LucideIcons.x,
                onPressed: () => Navigator.of(context).pop(_reason.text.trim()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The body of the reschedule sheet (chrome from [showAppSheet]): pick the
/// visit (if more than one is reschedulable), a new date and a time window,
/// then PATCH the booking.
class _RescheduleSheet extends ConsumerStatefulWidget {
  const _RescheduleSheet({
    required this.bookingId,
    required this.visits,
    this.onDone,
  });

  final String bookingId;
  final List<Visit> visits;
  final VoidCallback? onDone;

  @override
  ConsumerState<_RescheduleSheet> createState() => _RescheduleSheetState();
}

class _RescheduleSheetState extends ConsumerState<_RescheduleSheet> {
  late String _visitId = widget.visits.first.id;
  DateTime? _date;
  int _slot = 0;
  bool _saving = false;
  bool _submitted = false;

  String? get _dateError => _date == null
      ? ref.read(translateProvider)('p4Customer.bookingDetail.pickDate')
      : null;

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (_dateError != null) return;
    setState(() => _saving = true);
    final d = _date!;
    final ymd =
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    try {
      await ref.read(customerApiProvider).rescheduleBooking(
            widget.bookingId,
            RescheduleInput(
              visitId: _visitId,
              newDate: ymd,
              timeWindowStart: _rescheduleSlots[_slot].start,
              timeWindowEnd: _rescheduleSlots[_slot].end,
            ),
          );
      if (!mounted) return;
      ref.invalidate(bookingDetailProvider(widget.bookingId));
      ref.invalidate(customerBookingsProvider);
      ref.invalidate(visitDetailProvider(_visitId));
      Navigator.of(context).pop();
      AppToast.show(context,
          ref.read(translateProvider)('p4Customer.bookingDetail.rescheduled'));
      widget.onDone?.call();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.show(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final multi = widget.visits.length > 1;
    final today = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (multi) ...[
          AppSelectField<String>(
            label: t('p4Customer.bookingDetail.whichVisit'),
            title: t('p4Customer.bookingDetail.selectVisit'),
            icon: LucideIcons.calendarDays,
            value: _visitId,
            options: [
              for (final v in widget.visits)
                (
                  value: v.id,
                  label:
                      '${_fmtDate(v.scheduledDate)} · ${formatTimeRange12(v.timeWindowStart, v.timeWindowEnd)}'
                ),
            ],
            onChanged: (v) => setState(() => _visitId = v),
          ),
          const SizedBox(height: Space.md),
        ],
        AppDateField(
          label: t('p4Customer.bookingDetail.newDate'),
          value: _date,
          firstDate: DateTime(today.year, today.month, today.day),
          lastDate: DateTime(today.year + 1, today.month, today.day),
          errorText: _submitted ? _dateError : null,
          onChanged: (d) => setState(() => _date = d),
        ),
        const SizedBox(height: Space.md),
        AppText(t('p4Customer.bookingDetail.timeWindow'),
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: c.textMuted),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (var i = 0; i < _rescheduleSlots.length; i++)
              GestureDetector(
                onTap: () => setState(() => _slot = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: 10),
                  decoration: BoxDecoration(
                    color: _slot == i ? c.brand(50) : c.surface,
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(
                        color: _slot == i ? c.brand(400) : c.border,
                        width: _slot == i ? 2 : 1),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_rescheduleSlots[i].icon,
                          size: 18, color: c.brand(700)),
                      const SizedBox(width: Space.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppText(
                              t('p4Customer.bookingDetail.slots.${_rescheduleSlots[i].nameKey}'),
                              variant: TypeVariant.small,
                              weight: AppFontWeight.bold),
                          AppText(
                              '${_rescheduleSlots[i].start}–${_rescheduleSlots[i].end}',
                              variant: TypeVariant.caption,
                              color: c.textMuted),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.lg),
        AppButton(
          label: t('p4Customer.bookingDetail.confirmNewTime'),
          icon: LucideIcons.calendarCheck,
          block: true,
          loading: _saving,
          onPressed: _saving ? null : _submit,
        ),
      ],
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(Space.lg),
      children: const [
        Skeleton(height: 120),
        SizedBox(height: Space.xl),
        Skeleton(height: 180),
        SizedBox(height: Space.lg),
        Skeleton(height: 80),
        SizedBox(height: Space.lg),
        Skeleton(height: 80),
      ],
    );
  }
}
