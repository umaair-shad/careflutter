import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_error.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/shadows.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/map_embed.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../calling/call_controller.dart';
import '../data/customer_providers.dart';
import '../domain/medical_order.dart';
import '../domain/review.dart';
import '../domain/visit.dart';
import '../domain/visit_location.dart';

/// GET /customer/visits/:id, keyed by visit id.
final visitDetailProvider =
    FutureProvider.autoDispose.family<CustomerVisitDetail, String>((ref, id) {
  return ref.watch(customerApiProvider).getVisit(id);
});

/// GET /customer/visits/:id/medical-orders, keyed by visit id.
final visitMedicalOrdersProvider =
    FutureProvider.autoDispose.family<List<MedicalOrder>, String>((ref, id) {
  return ref.watch(customerApiProvider).visitMedicalOrders(id);
});

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// The ordered visit lifecycle used by the step tracker.
const List<(String, String)> _trackerSteps = [
  ('REQUESTED', 'Requested'),
  ('CONFIRMED', 'Confirmed'),
  ('EN_ROUTE', 'En route'),
  ('CHECKED_IN', 'Checked in'),
  ('IN_PROGRESS', 'In progress'),
  ('COMPLETED', 'Completed'),
];

String _serviceLabel(String s) => switch (s) {
      'NURSING' => 'Nursing',
      'PHYSIOTHERAPY' => 'Physiotherapy',
      'POST_SURGERY_CARE' => 'Post-surgery care',
      'ELDERLY_CARE' => 'Elderly care',
      'DOCTOR' => 'Doctor visit',
      _ => s,
    };

String _specialtyLabel(String s) => switch (s) {
      'NURSING' => 'Registered Nurse',
      'PHYSIOTHERAPY' => 'Physiotherapist',
      'POST_SURGERY_CARE' => 'Post-surgery care',
      'ELDERLY_CARE' => 'Elderly care attendant',
      'DOCTOR' => 'Doctor',
      _ => s,
    };

String _fmtDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

String _fmtDateTime(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final local = d.toLocal();
  final h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final mm = local.minute.toString().padLeft(2, '0');
  final ap = local.hour < 12 ? 'AM' : 'PM';
  return '${local.day} ${_months[local.month - 1]}, $h12:$mm $ap';
}

/// Full detail for a single visit: a vertical status tracker, the caregiver and
/// schedule, the post-visit note, the doctor's medical orders, plus rate-visit
/// and safety actions. Ported from RN `VisitDetailScreen`.
class VisitDetailScreen extends ConsumerStatefulWidget {
  const VisitDetailScreen({super.key, required this.visitId});

  final String visitId;

  @override
  ConsumerState<VisitDetailScreen> createState() => _VisitDetailScreenState();
}

class _VisitDetailScreenState extends ConsumerState<VisitDetailScreen> {
  bool _submitting = false;

  Future<void> _rate() async {
    final rating = await _showStarPicker(context);
    if (rating == null) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(customerApiProvider)
          .reviewVisit(widget.visitId, ReviewInput(rating: rating));
      if (!mounted) return;
      ref.invalidate(visitDetailProvider(widget.visitId));
      AppToast.show(context, 'Thanks for your review');
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _safety() {
    final c = context.care;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _SafetySheet(visitId: widget.visitId),
    );
  }

  void _call() {
    // Audio call to the caregiver; the server resolves the callee from the
    // visit's other participant, so only the visitId is needed.
    ref
        .read(callControllerProvider.notifier)
        .startCall(widget.visitId, peerName: 'Caregiver');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(visitDetailProvider(widget.visitId));
    return AppScreen(
      title: 'Visit details',
      showBack: true,
      scroll: false,
      padding: EdgeInsets.zero,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Call caregiver',
            onPressed: _call,
            icon: Icon(LucideIcons.phone, color: context.care.primaryText),
          ),
          IconButton(
            tooltip: 'Safety & SOS',
            onPressed: _safety,
            icon: Icon(LucideIcons.siren, color: context.care.danger),
          ),
        ],
      ),
      child: async.when(
        loading: () => const _VisitSkeleton(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(visitDetailProvider(widget.visitId)),
        ),
        data: (detail) => _content(context, detail),
      ),
    );
  }

  Widget _content(BuildContext context, CustomerVisitDetail detail) {
    final v = detail.visit;
    final b = detail.booking.booking;
    final completed = v.status == 'COMPLETED';
    final cancelled = v.status == 'CANCELLED';
    final addr = detail.booking.address;
    final lat = double.tryParse(addr.latitude);
    final lng = double.tryParse(addr.longitude);
    final onTheWay = v.status == 'EN_ROUTE' || v.status == 'CHECKED_IN';

    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xxl),
      children: [
        _HeaderCard(
          service: _serviceLabel(b.serviceType),
          date: _fmtDate(v.scheduledDate),
          time: '${v.timeWindowStart} – ${v.timeWindowEnd}',
          status: v.status,
        ),
        const SizedBox(height: Space.xl),
        if (onTheWay && lat != null && lng != null && lat != 0 && lng != 0) ...[
          _OnTheWaySection(
            visitId: widget.visitId,
            status: v.status,
            addrLat: lat,
            addrLng: lng,
          ),
          const SizedBox(height: Space.lg),
        ],
        if (cancelled)
          _NoticeCard(
            icon: LucideIcons.circleX,
            text: 'This visit was cancelled.',
          )
        else
          _Section(
            title: 'Status',
            child: _StepTracker(visit: v, history: detail.statusHistory),
          ),
        const SizedBox(height: Space.lg),
        _Section(
          title: 'Caregiver',
          child: _Tile(
            icon: LucideIcons.shieldPlus,
            title: _specialtyLabel(b.serviceType),
            subtitle: 'Your caregiver',
          ),
        ),
        const SizedBox(height: Space.lg),
        _Section(
          title: 'Patient',
          child: _Tile(
            icon: LucideIcons.user,
            title: detail.booking.patient.name.isEmpty
                ? 'Patient'
                : detail.booking.patient.name,
            subtitle: detail.booking.address.city,
          ),
        ),
        if (detail.note != null) ...[
          const SizedBox(height: Space.lg),
          _Section(
            title: 'Visit notes',
            child: _NoteCard(
              summary: detail.note!.summary,
              submittedAt: detail.note!.submittedAt,
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        _MedicalOrders(visitId: widget.visitId),
        if (completed) ...[
          const SizedBox(height: Space.lg),
          _Section(
            title: 'Your review',
            child: detail.review != null
                ? _ReviewCard(review: detail.review!)
                : Column(
                    children: [
                      _MutedCard(
                        icon: LucideIcons.star,
                        text: 'How was this visit? Your feedback helps other '
                            'families.',
                      ),
                      const SizedBox(height: Space.md),
                      AppButton(
                        label: 'Rate visit',
                        icon: LucideIcons.star,
                        block: true,
                        loading: _submitting,
                        onPressed: _submitting ? null : _rate,
                      ),
                    ],
                  ),
          ),
        ],
        SizedBox(height: MediaQuery.of(context).padding.bottom),
      ],
    );
  }
}

/// The live "on the way" panel: a map that tracks the caregiver's position and,
/// while EN_ROUTE, a prominent ETA banner. Seeds the latest fix from
/// `GET /customer/visits/:id/location`, then live-updates from the
/// `visit.location` socket event scoped to this visit.
class _OnTheWaySection extends ConsumerStatefulWidget {
  const _OnTheWaySection({
    required this.visitId,
    required this.status,
    required this.addrLat,
    required this.addrLng,
  });

  final String visitId;
  final String status;
  final double addrLat;
  final double addrLng;

  @override
  ConsumerState<_OnTheWaySection> createState() => _OnTheWaySectionState();
}

class _OnTheWaySectionState extends ConsumerState<_OnTheWaySection> {
  VisitLocationFix? _fix;
  StreamSubscription<RealtimeEvent>? _sub;

  bool get _enRoute => widget.status == 'EN_ROUTE';

  @override
  void initState() {
    super.initState();
    _seed();
    _sub = ref.read(realtimeServiceProvider).events.listen(_onEvent);
  }

  /// One pull on open so the map/ETA show immediately (REST fallback), without
  /// clobbering any newer live fix that may have arrived meanwhile.
  Future<void> _seed() async {
    try {
      final fix =
          await ref.read(customerApiProvider).getVisitLocation(widget.visitId);
      if (!mounted || fix == null) return;
      if (_fix == null || fix.at.isAfter(_fix!.at)) {
        setState(() => _fix = fix);
      }
    } catch (_) {
      // No fix / caregiver not EN_ROUTE → just show the plain address map.
    }
  }

  void _onEvent(RealtimeEvent e) {
    if (e.event != 'visit.location') return;
    final data = e.data;
    if (data is! Map || data['visitId'] != widget.visitId) return;
    final fix = VisitLocationFix.fromJson(Map<String, dynamic>.from(data));
    if (!mounted) return;
    setState(() => _fix = fix);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fix = _fix;
    final hasFix = fix != null && fix.lat != 0 && fix.lng != 0;
    return _Section(
      title: 'On the way',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_enRoute) ...[
            _EtaBanner(eta: fix?.etaMinutes, estimate: fix?.estimate ?? false),
            const SizedBox(height: Space.md),
          ],
          if (hasFix)
            MapEmbed(
              lat: fix.lat,
              lng: fix.lng,
              destLat: widget.addrLat,
              destLng: widget.addrLng,
              height: 180,
            )
          else
            MapEmbed(lat: widget.addrLat, lng: widget.addrLng, height: 180),
        ],
      ),
    );
  }
}

/// A prominent "Arrives in ~X min" banner. Falls back to a plain "On the way"
/// line when no ETA is available yet; phrases a fallback estimate as "about".
class _EtaBanner extends StatelessWidget {
  const _EtaBanner({required this.eta, required this.estimate});
  final int? eta;
  final bool estimate;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final String label;
    if (eta == null) {
      label = 'On the way';
    } else if (estimate) {
      label = 'Arrives in about $eta min';
    } else {
      label = 'Arrives in ~$eta min';
    }
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      decoration: BoxDecoration(
        color: c.accent(50),
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.accent(200)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.accent(100),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(LucideIcons.navigation, color: c.accent(700), size: 18),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(label,
                    variant: TypeVariant.lead,
                    weight: AppFontWeight.bold,
                    color: c.accent(700)),
                AppText(
                  eta == null
                      ? 'Your caregiver is heading to you.'
                      : 'Your caregiver is on the way.',
                  variant: TypeVariant.caption,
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

Future<int?> _showStarPicker(BuildContext context) {
  final c = context.care;
  return showDialog<int>(
    context: context,
    builder: (dialogCtx) {
      var rating = 0;
      return StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: c.surface,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
          title: AppText('Rate this visit',
              variant: TypeVariant.lead, weight: AppFontWeight.bold),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppText('Tap a star to rate.',
                  variant: TypeVariant.small, color: c.textMuted),
              const SizedBox(height: Space.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    GestureDetector(
                      onTap: () => setLocal(() => rating = i),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          i <= rating
                              ? LucideIcons.star
                              : LucideIcons.star,
                          color: i <= rating ? c.accent(500) : c.borderStrong,
                          size: 36,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: AppText('Cancel',
                  weight: AppFontWeight.semibold, color: c.textMuted),
            ),
            TextButton(
              onPressed: rating == 0
                  ? null
                  : () => Navigator.of(dialogCtx).pop(rating),
              child: AppText('Submit',
                  weight: AppFontWeight.bold,
                  color: rating == 0 ? c.textMuted : c.brand(700)),
            ),
          ],
        ),
      );
    },
  );
}

/// The Safety & SOS sheet: an optional note and a prominent red Send SOS action
/// that confirms, calls POST /sos, then shows who was notified.
class _SafetySheet extends ConsumerStatefulWidget {
  const _SafetySheet({required this.visitId});
  final String visitId;

  @override
  ConsumerState<_SafetySheet> createState() => _SafetySheetState();
}

class _SafetySheetState extends ConsumerState<_SafetySheet> {
  final _note = TextEditingController();
  bool _sending = false;
  ({int admins, int contacts})? _sent;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final c = context.care;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
        title: AppText('Send an SOS?',
            variant: TypeVariant.lead, weight: AppFontWeight.bold),
        content: AppText(
          'This alerts the CareSaath safety team and your emergency contacts '
          'about this visit right away. Only use it in a real emergency.',
          color: c.textMuted,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: AppText('Cancel',
                weight: AppFontWeight.semibold, color: c.textMuted),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: AppText('Send SOS',
                weight: AppFontWeight.bold, color: c.feedback('danger700')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _sending = true);
    final note = _note.text.trim();
    try {
      final res = await ref.read(customerApiProvider).sos(
            visitId: widget.visitId,
            note: note.isEmpty ? null : note,
          );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sent = (admins: res.notifiedAdmins, contacts: res.notifiedContacts);
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.show(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final insets = MediaQuery.of(context).viewInsets.bottom;
    final sent = _sent;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              Space.lg, Space.md, Space.lg, Space.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              if (sent != null)
                _SosSuccess(admins: sent.admins, contacts: sent.contacts)
              else ...[
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.dangerSoft,
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(LucideIcons.siren,
                          color: c.feedback('danger700'), size: 24),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppText('Safety & SOS',
                              variant: TypeVariant.title,
                              weight: AppFontWeight.bold),
                          const SizedBox(height: 2),
                          AppText(
                              'Alert our team and your emergency contacts.',
                              variant: TypeVariant.small, color: c.textMuted),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.lg),
                AppTextField(
                  label: 'Add a note (optional)',
                  hint: "What's happening? (optional)",
                  controller: _note,
                  keyboardType: TextInputType.multiline,
                ),
                const SizedBox(height: Space.xl),
                AppButton(
                  label: 'Send SOS',
                  icon: LucideIcons.siren,
                  variant: ButtonVariant.danger,
                  block: true,
                  loading: _sending,
                  onPressed: _sending ? null : _send,
                ),
                const SizedBox(height: Space.sm),
                AppText(
                  'Use only in a real emergency.',
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                  align: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SosSuccess extends StatelessWidget {
  const _SosSuccess({required this.admins, required this.contacts});
  final int admins;
  final int contacts;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final parts = <String>[
      if (admins > 0) 'our safety team',
      if (contacts > 0)
        '$contacts emergency contact${contacts == 1 ? '' : 's'}',
    ];
    final who = parts.isEmpty
        ? 'our safety team'
        : parts.length == 1
            ? parts.first
            : '${parts.first} and ${parts.last}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: c.feedback('success50'), shape: BoxShape.circle),
          child: Icon(LucideIcons.shieldCheck,
              color: c.feedback('success700'), size: 28),
        ),
        const SizedBox(height: Space.md),
        AppText('Help is on the way',
            variant: TypeVariant.title,
            weight: AppFontWeight.bold,
            align: TextAlign.center),
        const SizedBox(height: Space.xs),
        AppText('We notified $who. Stay where you are if it is safe to do so.',
            color: c.textMuted, align: TextAlign.center),
        const SizedBox(height: Space.xl),
        AppButton(
          label: 'Done',
          block: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.service,
    required this.date,
    required this.time,
    required this.status,
  });
  final String service;
  final String date;
  final String time;
  final String status;

  ({Color bg, Color fg, String label}) _chip(BuildContext ctx) {
    final c = ctx.care;
    switch (status) {
      case 'COMPLETED':
        return (bg: c.brand(50), fg: c.brand(700), label: 'Completed');
      case 'IN_PROGRESS':
        return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: 'In progress');
      case 'CHECKED_IN':
        return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: 'Checked in');
      case 'EN_ROUTE':
        return (bg: c.accent(50), fg: c.accent(700), label: 'En route');
      case 'CONFIRMED':
        return (bg: c.feedback('success50'), fg: c.feedback('success700'), label: 'Confirmed');
      case 'CANCELLED':
        return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: 'Cancelled');
      default:
        return (bg: c.accent(50), fg: c.accent(700), label: 'Requested');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final st = _chip(context);
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
        boxShadow: Shadows.card(dark: c.isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: AppText(service,
                    variant: TypeVariant.lead,
                    weight: AppFontWeight.bold,
                    maxLines: 2),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
              AppText(date, variant: TypeVariant.small, color: c.textMuted),
              const SizedBox(width: Space.md),
              Icon(LucideIcons.clock, size: 16, color: c.textMuted),
              const SizedBox(width: 6),
              AppText(time, variant: TypeVariant.small, color: c.textMuted),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepTracker extends StatelessWidget {
  const _StepTracker({required this.visit, required this.history});
  final Visit visit;
  final List<VisitStatusHistory> history;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final times = <String, String>{};
    for (final h in history) {
      times[h.toStatus] = h.at;
    }
    final currentIndex =
        _trackerSteps.indexWhere((s) => s.$1 == visit.status);

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < _trackerSteps.length; i++)
            _StepRow(
              label: _trackerSteps[i].$2,
              at: times[_trackerSteps[i].$1],
              isFirst: i == 0,
              isLast: i == _trackerSteps.length - 1,
              done: currentIndex >= 0 && i < currentIndex ||
                  times.containsKey(_trackerSteps[i].$1),
              active: i == currentIndex,
              nextDone: currentIndex >= 0 && i < currentIndex ||
                  (i + 1 < _trackerSteps.length &&
                      times.containsKey(_trackerSteps[i + 1].$1)),
            ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.label,
    required this.at,
    required this.isFirst,
    required this.isLast,
    required this.done,
    required this.active,
    required this.nextDone,
  });
  final String label;
  final String? at;
  final bool isFirst;
  final bool isLast;
  final bool done;
  final bool active;
  final bool nextDone;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final reached = done || active;
    final dotColor = reached ? c.brand(700) : c.surface;
    final ringColor = reached ? c.brand(700) : c.borderStrong;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 2,
                    color: isFirst
                        ? Colors.transparent
                        : (done || active ? c.brand(700) : c.border),
                  ),
                ),
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: ringColor, width: 2),
                  ),
                  child: done
                      ? const Icon(LucideIcons.check,
                          size: 11, color: Colors.white)
                      : null,
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: isLast
                        ? Colors.transparent
                        : (nextDone ? c.brand(700) : c.border),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppText(label,
                      weight: active || done
                          ? AppFontWeight.bold
                          : AppFontWeight.medium,
                      color: reached ? c.text : c.textMuted),
                  if (at != null)
                    AppText(_fmtDateTime(at!),
                        variant: TypeVariant.caption, color: c.textMuted),
                ],
              ),
            ),
          ),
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
          padding: const EdgeInsets.only(left: 2, bottom: Space.sm),
          child: AppText(title,
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
              color: c.textMuted),
        ),
        child,
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, this.subtitle});
  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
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
            child: Icon(icon, color: c.brand(700), size: 22),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(title, weight: AppFontWeight.bold, maxLines: 1),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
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

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.summary, required this.submittedAt});
  final String summary;
  final String submittedAt;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(summary, color: c.text),
          if (submittedAt.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            AppText(_fmtDateTime(submittedAt),
                variant: TypeVariant.caption, color: c.textMuted),
          ],
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});
  final Review review;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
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
              for (var i = 1; i <= 5; i++)
                Icon(
                  i <= review.rating
                      ? LucideIcons.star
                      : LucideIcons.star,
                  color: i <= review.rating ? c.accent(500) : c.borderStrong,
                  size: 20,
                ),
            ],
          ),
          if ((review.comment ?? '').isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            AppText(review.comment!, color: c.textMuted),
          ],
        ],
      ),
    );
  }
}

class _MedicalOrders extends ConsumerWidget {
  const _MedicalOrders({required this.visitId});
  final String visitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(visitMedicalOrdersProvider(visitId));
    return async.when(
      loading: () => const _Section(
        title: 'Medical orders',
        child: Skeleton(height: 72),
      ),
      // A visit with no orders (or an unauthorized/absent endpoint) simply
      // shows nothing rather than an error block.
      error: (_, _) => const SizedBox.shrink(),
      data: (orders) {
        if (orders.isEmpty) return const SizedBox.shrink();
        return _Section(
          title: 'Medical orders · ${orders.length}',
          child: Column(
            children: [
              for (var i = 0; i < orders.length; i++) ...[
                if (i > 0) const SizedBox(height: Space.sm),
                _OrderCard(order: orders[i]),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});
  final MedicalOrder order;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((order.diagnosis ?? '').isNotEmpty) ...[
            AppText('Diagnosis',
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: c.textMuted),
            const SizedBox(height: 2),
            AppText(order.diagnosis!, weight: AppFontWeight.semibold),
          ],
          if (order.medicines.isNotEmpty) ...[
            if ((order.diagnosis ?? '').isNotEmpty)
              const SizedBox(height: Space.md),
            AppText('Medicines',
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: c.textMuted),
            const SizedBox(height: Space.xs),
            for (final m in order.medicines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3, right: Space.sm),
                      child: Icon(LucideIcons.pill,
                          size: 15, color: c.brand(600)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppText(m.name, weight: AppFontWeight.semibold, maxLines: 2),
                          if (_medSub(m).isNotEmpty)
                            AppText(_medSub(m),
                                variant: TypeVariant.caption,
                                color: c.textMuted,
                                maxLines: 2),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (order.labTests.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            AppText('Lab tests',
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: c.textMuted),
            const SizedBox(height: Space.xs),
            for (final t in order.labTests)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3, right: Space.sm),
                      child: Icon(LucideIcons.flaskConical,
                          size: 15, color: c.accent(600)),
                    ),
                    Expanded(
                      child: AppText(
                        (t.instructions ?? '').isEmpty
                            ? t.name
                            : '${t.name} — ${t.instructions}',
                        variant: TypeVariant.small,
                        maxLines: 3,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _medSub(Medicine m) {
    final parts = <String>[
      if ((m.dosage ?? '').isNotEmpty) m.dosage!,
      if ((m.frequency ?? '').isNotEmpty) m.frequency!,
      if ((m.duration ?? '').isNotEmpty) m.duration!,
    ];
    return parts.join(' · ');
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.dangerSoft,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.feedback('danger200')),
      ),
      child: Row(
        children: [
          Icon(icon, color: c.feedback('danger700'), size: 20),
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

class _MutedCard extends StatelessWidget {
  const _MutedCard({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Row(
        children: [
          Icon(icon, color: c.brand(600), size: 20),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(text, variant: TypeVariant.small, color: c.brand(800)),
          ),
        ],
      ),
    );
  }
}

class _VisitSkeleton extends StatelessWidget {
  const _VisitSkeleton();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(Space.lg),
      children: const [
        Skeleton(height: 96),
        SizedBox(height: Space.xl),
        Skeleton(height: 220),
        SizedBox(height: Space.lg),
        Skeleton(height: 72),
      ],
    );
  }
}
