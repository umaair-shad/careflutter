import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/map_embed.dart';
import '../../../shared/widgets/otp_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../calling/call_controller.dart';
import '../data/caregiver_providers.dart';
import '../domain/booking.dart';
import '../domain/enums.dart';
import '../domain/medical_order.dart';
import '../domain/visit.dart';

/// GET /caregiver/visits/:id, keyed by visit id.
final cgVisitDetailProvider =
    FutureProvider.autoDispose.family<CaregiverVisitDetail, String>((ref, id) {
  return ref.watch(caregiverApiProvider).getVisit(id);
});

/// GET /caregiver/visits/:id/medical-orders, keyed by visit id.
final cgVisitMedicalOrdersProvider =
    FutureProvider.autoDispose.family<List<MedicalOrder>, String>((ref, id) {
  return ref.watch(caregiverApiProvider).listMedicalOrders(id);
});

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// The ordered visit lifecycle used by the step tracker.
const List<VisitStatus> _trackerSteps = [
  VisitStatus.confirmed,
  VisitStatus.enRoute,
  VisitStatus.checkedIn,
  VisitStatus.inProgress,
  VisitStatus.completed,
];

/// Localized label for a tracker step status.
String _trackerLabel(Translate t, VisitStatus s) => switch (s) {
      VisitStatus.confirmed => t('p4Caregiver.status.confirmed'),
      VisitStatus.enRoute => t('p4Caregiver.status.enRoute'),
      VisitStatus.checkedIn => t('p4Caregiver.status.checkedIn'),
      VisitStatus.inProgress => t('p4Caregiver.status.inProgress'),
      VisitStatus.completed => t('p4Caregiver.status.completed'),
      _ => '',
    };

/// Monotonic progress rank so out-of-tracker states (e.g. CHECKED_OUT) still
/// place correctly between their neighbours.
int _rank(VisitStatus s) => switch (s) {
      VisitStatus.requested => 0,
      VisitStatus.confirmed => 1,
      VisitStatus.enRoute => 2,
      VisitStatus.checkedIn => 3,
      VisitStatus.inProgress => 4,
      VisitStatus.checkedOut => 5,
      VisitStatus.completed => 6,
      VisitStatus.declined || VisitStatus.cancelled => -1,
    };

/// A glyph that reads the lifecycle moment at a glance (hero + tracker).
IconData _statusIcon(VisitStatus s) => switch (s) {
      VisitStatus.requested => LucideIcons.hourglass,
      VisitStatus.confirmed => LucideIcons.calendarCheck,
      VisitStatus.enRoute => LucideIcons.navigation,
      VisitStatus.checkedIn => LucideIcons.logIn,
      VisitStatus.inProgress => LucideIcons.activity,
      VisitStatus.checkedOut => LucideIcons.logOut,
      VisitStatus.completed => LucideIcons.circleCheck,
      VisitStatus.cancelled || VisitStatus.declined => LucideIcons.circleX,
    };

String _specialtyLabel(Translate t, Specialty s) => switch (s) {
      Specialty.nursing => t('p4Caregiver.service.nursing'),
      Specialty.physiotherapy => t('p4Caregiver.service.physiotherapy'),
      Specialty.postSurgeryCare => t('p4Caregiver.service.postSurgeryCare'),
      Specialty.elderlyCare => t('p4Caregiver.service.elderlyCare'),
      Specialty.doctor => t('p4Caregiver.service.doctor'),
    };

String _relationLabel(Translate t, PatientRelation r) => r == PatientRelation.self
    ? t('p4Caregiver.detail.self')
    : t('p4Caregiver.detail.familyMember');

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

/// Opens the device's maps app with turn-by-turn directions to [lat],[lng].
/// Falls back to a toast if no maps app can handle the request.
Future<void> _openMaps(
    BuildContext context, Translate t, double lat, double lng) async {
  final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      AppToast.show(context, t('p4Caregiver.detail.couldntOpenMaps'),
          error: true);
    }
  } catch (_) {
    if (context.mounted) {
      AppToast.show(context, t('p4Caregiver.detail.couldntOpenMaps'),
          error: true);
    }
  }
}

({Color bg, Color fg, String label}) _chip(
    BuildContext ctx, Translate t, VisitStatus s) {
  final c = ctx.care;
  switch (s) {
    case VisitStatus.completed:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Caregiver.status.completed')
      );
    case VisitStatus.checkedOut:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.checkedOut')
      );
    case VisitStatus.inProgress:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.inProgress')
      );
    case VisitStatus.checkedIn:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.checkedIn')
      );
    case VisitStatus.enRoute:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.enRoute')
      );
    case VisitStatus.confirmed:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: t('p4Caregiver.status.confirmed')
      );
    case VisitStatus.cancelled:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.cancelled')
      );
    case VisitStatus.declined:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.declined')
      );
    case VisitStatus.requested:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.requested')
      );
  }
}

/// Full detail for a single caregiver visit: the patient context, prescriptions,
/// a vertical lifecycle tracker, the next lifecycle action (en route → check in
/// → check out → add note), and the doctor's medical orders.
class CgVisitDetailScreen extends ConsumerStatefulWidget {
  const CgVisitDetailScreen({super.key, required this.visitId});

  final String visitId;

  @override
  ConsumerState<CgVisitDetailScreen> createState() =>
      _CgVisitDetailScreenState();
}

class _CgVisitDetailScreenState extends ConsumerState<CgVisitDetailScreen> {
  bool _busy = false;

  /// Live-location sharing while EN_ROUTE: a periodic GPS post to the backend,
  /// which derives the customer's ETA. Null when not sharing.
  Timer? _shareTimer;

  /// Guards the one-time reconcile for a status that is already resolved on the
  /// first build (the listener only fires on subsequent changes).
  bool _syncedInitial = false;

  String get _id => widget.visitId;

  Translate get _t => ref.read(translateProvider);

  void _refresh() => ref.invalidate(cgVisitDetailProvider(_id));

  /// Begins posting the caregiver's position every ~12s (idempotent), firing an
  /// immediate fix so the customer's ETA appears without waiting a full tick.
  void _startSharing() {
    if (_shareTimer != null) return;
    _postLocation();
    _shareTimer =
        Timer.periodic(const Duration(seconds: 12), (_) => _postLocation());
  }

  void _stopSharing() {
    _shareTimer?.cancel();
    _shareTimer = null;
  }

  /// Sharing is on only while EN_ROUTE; any other (known) status turns it off.
  void _syncSharing(VisitStatus? status) {
    if (status == VisitStatus.enRoute) {
      _startSharing();
    } else if (status != null) {
      _stopSharing();
    }
  }

  Future<void> _postLocation() async {
    final loc = await ref.read(locationServiceProvider).current();
    if (loc == null || !mounted) return;
    try {
      await ref
          .read(caregiverApiProvider)
          .postVisitLocation(_id, loc.lat, loc.lng);
    } on ApiError {
      // Transient (e.g. a race on leaving EN_ROUTE); the next tick retries.
    }
  }

  @override
  void dispose() {
    _stopSharing();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enRoute() => _run(() async {
        await ref.read(caregiverApiProvider).enRoute(_id);
        if (!mounted) return;
        // Start sharing straight away (immediate fix) — the reload below will
        // also keep it running via the status listener.
        _startSharing();
        _refresh();
        AppToast.show(context, _t('p4Caregiver.detail.onMyWayToast'));
      });

  Future<void> _checkIn() => _run(() async {
        final api = ref.read(caregiverApiProvider);
        // The code is SMSed to the customer; the caregiver enters it here.
        final sent = await api.checkInOtp(_id);
        if (!mounted) return;
        final code = await _askOtp(sentTo: sent.sentTo);
        if (code == null || code.isEmpty) return;
        await api.checkIn(_id, CheckInInput(method: CheckMethod.otp, code: code));
        if (!mounted) return;
        _refresh();
        AppToast.show(context, _t('p4Caregiver.detail.checkedInToast'));
      });

  Future<void> _checkOut() => _run(() async {
        final ok = await _confirm(
          title: _t('p4Caregiver.detail.checkOutTitle'),
          message: _t('p4Caregiver.detail.checkOutMessage'),
          cta: _t('p4Caregiver.detail.checkOut'),
        );
        if (ok != true) return;
        await ref
            .read(caregiverApiProvider)
            .checkOut(_id, const CheckInInput(method: CheckMethod.gps));
        if (!mounted) return;
        _refresh();
        AppToast.show(context, _t('p4Caregiver.detail.checkedOutToast'));
      });

  Future<void> _addNote() => _run(() async {
        final summary = await _askNote();
        if (summary == null || summary.isEmpty) return;
        await ref.read(caregiverApiProvider).addVisitNote(_id, summary);
        if (!mounted) return;
        _refresh();
        AppToast.show(context, _t('p4Caregiver.detail.noteSaved'));
      });

  void _call() {
    // Audio call to the customer; the server resolves the callee from the
    // visit's other participant. Use the customer's name when loaded.
    final name = ref.read(cgVisitDetailProvider(_id)).value?.customer.fullName;
    ref.read(callControllerProvider.notifier).startCall(
          _id,
          peerName: (name == null || name.isEmpty)
              ? _t('p4Caregiver.detail.customer')
              : name,
        );
  }

  Future<void> _openPrescription(PrescriptionDocument doc) async {
    try {
      final link = await ref
          .read(caregiverApiProvider)
          .prescriptionUrl(doc.bookingId, doc.id);
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: link.url));
      if (!mounted) return;
      AppToast.show(context, _t('p4Caregiver.detail.prescriptionCopied'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(cgVisitDetailProvider(_id));
    // Drive live-location sharing off the visit status: on while EN_ROUTE, off
    // for any other (known) status. The listener handles status transitions;
    // the one-time block below covers a status already resolved at first build.
    // The timer is cancelled in dispose.
    ref.listen<AsyncValue<CaregiverVisitDetail>>(
      cgVisitDetailProvider(_id),
      (prev, next) => _syncSharing(next.value?.visit.status),
    );
    final initialStatus = async.value?.visit.status;
    if (initialStatus != null && !_syncedInitial) {
      _syncedInitial = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncSharing(initialStatus);
      });
    }
    return AppScreen(
      title: t('p4Caregiver.detail.title'),
      showBack: true,
      scroll: false,
      padding: EdgeInsets.zero,
      trailing: IconButton(
        tooltip: t('p4Caregiver.detail.callCustomer'),
        onPressed: _call,
        icon: Icon(LucideIcons.phone, color: context.care.primaryText),
      ),
      child: async.when(
        loading: () => const _DetailSkeleton(),
        error: (e, _) => ErrorView(error: e, onRetry: _refresh),
        data: (detail) => _content(context, detail),
      ),
    );
  }

  Widget _content(BuildContext context, CaregiverVisitDetail detail) {
    final t = _t;
    final v = detail.visit;
    final b = detail.booking;
    final terminal =
        v.status == VisitStatus.cancelled || v.status == VisitStatus.declined;

    // Context line for the hero: relationship, plus city when present.
    final heroMeta = <String>[
      _relationLabel(t, detail.patient.relationship),
      if (detail.address.city.isNotEmpty) detail.address.city,
    ].join(' · ');

    return ListView(
      padding:
          const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xxl),
      children: [
        Entrance(
          child: _HeroHeader(
            patientName: detail.patient.name.isEmpty
                ? t('p4Caregiver.detail.patientFallback')
                : detail.patient.name,
            service: _specialtyLabel(t, b.serviceType),
            meta: heroMeta,
            date: _fmtDate(v.scheduledDate),
            time: '${v.timeWindowStart} – ${v.timeWindowEnd}',
            status: v.status,
          ),
        ),
        const SizedBox(height: Space.xl),
        Entrance(
          delay: const Duration(milliseconds: 60),
          child: _Section(
            icon: LucideIcons.mapPin,
            tint: context.care.brand(600),
            title: t('p4Caregiver.detail.patient'),
            child:
                _PatientCard(patient: detail.patient, address: detail.address),
          ),
        ),
        if (detail.prescriptions.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 120),
            child: _Section(
              icon: LucideIcons.fileText,
              tint: context.care.accent(600),
              title: t('p4Caregiver.detail.prescriptions',
                  {'count': detail.prescriptions.length}),
              child: Column(
                children: [
                  for (var i = 0; i < detail.prescriptions.length; i++) ...[
                    if (i > 0) const SizedBox(height: Space.sm),
                    _PrescriptionRow(
                      doc: detail.prescriptions[i],
                      onTap: () => _openPrescription(detail.prescriptions[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        if (!terminal) ...[
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 180),
            child: _Section(
              icon: LucideIcons.listChecks,
              tint: context.care.brand(600),
              title: t('p4Caregiver.detail.status'),
              child:
                  _StepTracker(status: v.status, history: detail.statusHistory),
            ),
          ),
          if (v.status == VisitStatus.enRoute) ...[
            const SizedBox(height: Space.md),
            const _LiveShareChip(),
          ],
        ] else ...[
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 120),
            child: _NoticeCard(
              icon: LucideIcons.circleX,
              text: v.status == VisitStatus.cancelled
                  ? t('p4Caregiver.detail.cancelledNotice')
                  : t('p4Caregiver.detail.declinedNotice'),
            ),
          ),
        ],
        ..._actions(detail),
        if (detail.note != null) ...[
          const SizedBox(height: Space.lg),
          Entrance(
            child: _Section(
              icon: LucideIcons.filePen,
              tint: context.care.feedback('success600'),
              title: t('p4Caregiver.detail.visitNote'),
              child: _NoteCard(
                summary: detail.note!.summary,
                submittedAt: detail.note!.submittedAt,
              ),
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        _MedicalOrders(visitId: _id),
        SizedBox(height: MediaQuery.of(context).padding.bottom),
      ],
    );
  }

  /// The lifecycle action area: the primary CTA for the current status, plus a
  /// secondary "Add visit note" while the visit is in progress.
  List<Widget> _actions(CaregiverVisitDetail detail) {
    final t = _t;
    final status = detail.visit.status;
    final hasNote = detail.note != null;
    final buttons = <Widget>[];

    switch (status) {
      case VisitStatus.confirmed:
        buttons.add(AppButton(
          label: t('p4Caregiver.detail.onMyWay'),
          icon: LucideIcons.navigation,
          block: true,
          loading: _busy,
          onPressed: _busy ? null : _enRoute,
        ));
      case VisitStatus.enRoute:
        buttons.add(AppButton(
          label: t('p4Caregiver.detail.checkIn'),
          icon: LucideIcons.logIn,
          block: true,
          loading: _busy,
          onPressed: _busy ? null : _checkIn,
        ));
      case VisitStatus.checkedIn:
      case VisitStatus.inProgress:
        buttons.add(AppButton(
          label: t('p4Caregiver.detail.checkOut'),
          icon: LucideIcons.logOut,
          block: true,
          loading: _busy,
          onPressed: _busy ? null : _checkOut,
        ));
        if (!hasNote) {
          buttons.add(AppButton(
            label: t('p4Caregiver.detail.addVisitNote'),
            icon: LucideIcons.filePen,
            variant: ButtonVariant.secondary,
            block: true,
            onPressed: _busy ? null : _addNote,
          ));
        }
      case VisitStatus.checkedOut:
        if (!hasNote) {
          buttons.add(AppButton(
            label: t('p4Caregiver.detail.addVisitNote'),
            icon: LucideIcons.filePen,
            block: true,
            loading: _busy,
            onPressed: _busy ? null : _addNote,
          ));
        }
      case VisitStatus.requested:
        buttons.add(_MutedCard(
          icon: LucideIcons.hourglass,
          text: t('p4Caregiver.detail.waitingConfirm'),
        ));
      case VisitStatus.completed:
      case VisitStatus.cancelled:
      case VisitStatus.declined:
        break;
    }

    if (buttons.isEmpty) return const [];
    return [
      const SizedBox(height: Space.lg),
      for (var i = 0; i < buttons.length; i++) ...[
        if (i > 0) const SizedBox(height: Space.md),
        buttons[i],
      ],
    ];
  }

  Future<String?> _askOtp({required String sentTo}) {
    final t = _t;
    final c = context.care;
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg)),
        title: AppText(t('p4Caregiver.detail.enterCode'),
            variant: TypeVariant.lead, weight: AppFontWeight.bold),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppText(t('p4Caregiver.detail.codeSent', {'sentTo': sentTo}),
                variant: TypeVariant.small, color: c.textMuted),
            const SizedBox(height: Space.lg),
            OtpField(
              controller: controller,
              onCompleted: (code) => Navigator.of(dialogCtx).pop(code),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: AppText(t('p4Caregiver.detail.cancel'),
                weight: AppFontWeight.semibold, color: c.textMuted),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: AppText(t('p4Caregiver.detail.checkIn'),
                weight: AppFontWeight.bold, color: c.brand(700)),
          ),
        ],
      ),
    );
  }

  Future<String?> _askNote() {
    final t = _t;
    final c = context.care;
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg)),
        title: AppText(t('p4Caregiver.detail.noteTitle'),
            variant: TypeVariant.lead, weight: AppFontWeight.bold),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppText(t('p4Caregiver.detail.notePrompt'),
                variant: TypeVariant.small, color: c.textMuted),
            const SizedBox(height: Space.lg),
            AppTextField(
              hint: t('p4Caregiver.detail.noteHint'),
              controller: controller,
              keyboardType: TextInputType.multiline,
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: AppText(t('p4Caregiver.detail.cancel'),
                weight: AppFontWeight.semibold, color: c.textMuted),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: AppText(t('p4Caregiver.detail.save'),
                weight: AppFontWeight.bold, color: c.brand(700)),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirm({
    required String title,
    required String message,
    required String cta,
  }) {
    final c = context.care;
    return showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg)),
        title: AppText(title,
            variant: TypeVariant.lead, weight: AppFontWeight.bold),
        content: AppText(message, variant: TypeVariant.small, color: c.textMuted),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: AppText(_t('p4Caregiver.detail.cancel'),
                weight: AppFontWeight.semibold, color: c.textMuted),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: AppText(cta,
                weight: AppFontWeight.bold, color: c.brand(700)),
          ),
        ],
      ),
    );
  }
}

/// A rich teal gradient hero: patient avatar + name, service, a glanceable
/// status pill and a big, unmistakable "current status" block, then the date
/// and time. White text on brand — the premium replacement for the flat card.
class _HeroHeader extends ConsumerWidget {
  const _HeroHeader({
    required this.patientName,
    required this.service,
    required this.meta,
    required this.date,
    required this.time,
    required this.status,
  });

  final String patientName;
  final String service;
  final String meta;
  final String date;
  final String time;
  final VisitStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final label = _chip(context, t, status).label;

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.brand(700), c.brand(900)],
        ),
        borderRadius: BorderRadius.circular(Radii.xl),
        boxShadow: [
          BoxShadow(
            color: c.brand(900).withValues(alpha: c.isDark ? 0.5 : 0.28),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Warm marigold glow for depth, clipped to the rounded hero.
          Positioned(
            right: -34,
            top: -34,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    CareColors.accentFixed(400).withValues(alpha: 0.22),
                    CareColors.accentFixed(400).withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Avatar(name: patientName, onDark: true, size: 46),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(patientName,
                            variant: TypeVariant.title,
                            weight: AppFontWeight.extrabold,
                            color: Colors.white,
                            maxLines: 1),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(LucideIcons.stethoscope,
                                size: 13, color: CareColors.brandFixed(100)),
                            const SizedBox(width: 5),
                            Flexible(
                              child: AppText(
                                  meta.isEmpty ? service : '$service · $meta',
                                  variant: TypeVariant.small,
                                  color: CareColors.brandFixed(100),
                                  maxLines: 1),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  _HeroStatusPill(label: label),
                ],
              ),
              const SizedBox(height: Space.lg),
              // The focal, big "current status" block.
              Container(
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(Radii.lg),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.16)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(_statusIcon(status),
                          size: 22, color: Colors.white),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppText(t('p4Caregiver.detail.status'),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: CareColors.brandFixed(100)),
                          const SizedBox(height: 1),
                          AppText(label,
                              variant: TypeVariant.lead,
                              weight: AppFontWeight.extrabold,
                              color: Colors.white,
                              maxLines: 1),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Icon(LucideIcons.calendar,
                      size: 14, color: CareColors.brandFixed(100)),
                  const SizedBox(width: 6),
                  AppText(date,
                      variant: TypeVariant.small,
                      color: CareColors.brandFixed(100)),
                  const SizedBox(width: Space.lg),
                  Icon(LucideIcons.clock,
                      size: 14, color: CareColors.brandFixed(100)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: AppText(time,
                        variant: TypeVariant.small,
                        color: CareColors.brandFixed(100),
                        maxLines: 1),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Glanceable translucent status tag for the hero, with a warm status dot.
class _HeroStatusPill extends StatelessWidget {
  const _HeroStatusPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: CareColors.accentFixed(400),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          AppText(label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: Colors.white),
        ],
      ),
    );
  }
}

class _PatientCard extends ConsumerWidget {
  const _PatientCard({required this.patient, required this.address});
  final PatientProfile patient;
  final Address address;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final ctx = <String>[
      _relationLabel(t, patient.relationship),
      if (address.city.isNotEmpty) address.city,
    ].join(' · ');
    final lat = double.tryParse(address.latitude);
    final lng = double.tryParse(address.longitude);
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _IconChip(icon: LucideIcons.user, tint: c.brand(600)),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(
                        patient.name.isEmpty
                            ? t('p4Caregiver.detail.patientFallback')
                            : patient.name,
                        weight: AppFontWeight.bold, maxLines: 1),
                    if (ctx.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      AppText(ctx,
                          variant: TypeVariant.small,
                          color: c.textMuted,
                          maxLines: 2),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (address.addressLine.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.mapPin, size: 16, color: c.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: AppText(address.addressLine,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 3),
                ),
              ],
            ),
          ],
          if (lat != null && lng != null && lat != 0 && lng != 0) ...[
            const SizedBox(height: Space.md),
            MapEmbed(lat: lat, lng: lng, height: 160),
            const SizedBox(height: Space.md),
            AppButton(
              label: t('p4Caregiver.detail.navigate'),
              icon: LucideIcons.navigation,
              variant: ButtonVariant.secondary,
              block: true,
              onPressed: () => _openMaps(context, t, lat, lng),
            ),
          ],
          if ((patient.medicalContext ?? '').isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(
                    color: c.brand(100).withValues(alpha: c.isDark ? 0.6 : 1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.heartPulse,
                          size: 14, color: c.brand(700)),
                      const SizedBox(width: 6),
                      AppText(t('p4Caregiver.detail.medicalContext'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: c.brand(800)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  AppText(patient.medicalContext!,
                      variant: TypeVariant.small, color: c.brand(800)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PrescriptionRow extends ConsumerWidget {
  const _PrescriptionRow({required this.doc, required this.onTap});
  final PrescriptionDocument doc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final isPdf = doc.mimeType.contains('pdf');
    return PremiumCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: onTap,
      child: Row(
        children: [
          _IconChip(
            icon: isPdf ? LucideIcons.fileText : LucideIcons.image,
            tint: c.accent(600),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(
                isPdf
                    ? t('p4Caregiver.detail.prescriptionPdf')
                    : t('p4Caregiver.detail.prescription'),
                weight: AppFontWeight.semibold, maxLines: 1),
          ),
          Icon(LucideIcons.copy, size: 18, color: c.textMuted),
        ],
      ),
    );
  }
}

class _StepTracker extends ConsumerWidget {
  const _StepTracker({required this.status, required this.history});
  final VisitStatus status;
  final List<VisitStatusHistory> history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final times = <VisitStatus, String>{};
    for (final h in history) {
      times[h.toStatus] = h.at;
    }
    final current = _rank(status);

    return PremiumCard(
      padding: const EdgeInsets.symmetric(
          horizontal: Space.md, vertical: Space.sm),
      child: Column(
        children: [
          for (var i = 0; i < _trackerSteps.length; i++)
            _StepRow(
              label: _trackerLabel(t, _trackerSteps[i]),
              at: times[_trackerSteps[i]],
              isFirst: i == 0,
              isLast: i == _trackerSteps.length - 1,
              done: current > _rank(_trackerSteps[i]),
              active: current == _rank(_trackerSteps[i]),
              nextDone: i + 1 < _trackerSteps.length &&
                  current > _rank(_trackerSteps[i]),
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
    final brand = c.brand(700);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 2.5,
                    color: isFirst
                        ? Colors.transparent
                        : (reached ? brand : c.border),
                  ),
                ),
                _Dot(done: done, active: active),
                Expanded(
                  child: Container(
                    width: 2.5,
                    color: isLast
                        ? Colors.transparent
                        : (nextDone ? brand : c.border),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Container(
                padding: active
                    ? const EdgeInsets.symmetric(
                        horizontal: Space.md, vertical: Space.sm)
                    : const EdgeInsets.symmetric(vertical: Space.sm),
                decoration: active
                    ? BoxDecoration(
                        color: c.brand(50),
                        borderRadius: BorderRadius.circular(Radii.md),
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(label,
                        weight: reached
                            ? AppFontWeight.bold
                            : AppFontWeight.medium,
                        color: active
                            ? c.brand(800)
                            : (done ? c.text : c.textMuted)),
                    if (at != null) ...[
                      const SizedBox(height: 1),
                      AppText(_fmtDateTime(at!),
                          variant: TypeVariant.caption,
                          color: active ? c.brand(700) : c.textMuted),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The tracker node: checked when done, a filled brand pip when active, a
/// hollow ring when still ahead.
class _Dot extends StatelessWidget {
  const _Dot({required this.done, required this.active});
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final brand = c.brand(700);
    if (done) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: brand, shape: BoxShape.circle),
        child: const Icon(LucideIcons.check, size: 13, color: Colors.white),
      );
    }
    if (active) {
      return Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: brand,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: brand.withValues(alpha: 0.35),
              blurRadius: 8,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Container(
          width: 8,
          height: 8,
          decoration:
              const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        ),
      );
    }
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: c.surface,
        shape: BoxShape.circle,
        border: Border.all(color: c.borderStrong, width: 2),
      ),
    );
  }
}

/// A section wrapper: a small coloured icon chip + muted title, then the block.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.child,
    this.icon,
    this.tint,
  });
  final String title;
  final Widget child;
  final IconData? icon;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: Space.sm),
          child: Row(
            children: [
              if (icon != null) ...[
                _IconChip(icon: icon!, tint: tint ?? c.brand(600), size: 26),
                const SizedBox(width: Space.sm),
              ],
              AppText(title,
                  variant: TypeVariant.small,
                  weight: AppFontWeight.bold,
                  color: c.textMuted),
            ],
          ),
        ),
        child,
      ],
    );
  }
}

/// A rounded, theme-tinted square holding a vibrant accent icon.
class _IconChip extends StatelessWidget {
  const _IconChip({required this.icon, required this.tint, this.size = 40});
  final IconData icon;
  final Color tint;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: c.isDark ? 0.24 : 0.12),
        borderRadius: BorderRadius.circular(size >= 36 ? Radii.md : Radii.sm),
      ),
      child: Icon(icon, size: size * 0.5, color: tint),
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
    return PremiumCard(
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
        borderRadius: BorderRadius.circular(Radii.lg + 4),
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

/// A subtle pill shown while EN_ROUTE, signalling that the caregiver's position
/// is being streamed to the customer for the live ETA.
class _LiveShareChip extends ConsumerWidget {
  const _LiveShareChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: c.accent(50),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.accent(200)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.navigation, size: 13, color: c.accent(700)),
            const SizedBox(width: 6),
            AppText(t('p4Caregiver.detail.liveShare'),
                variant: TypeVariant.caption,
                weight: AppFontWeight.semibold,
                color: c.accent(700)),
          ],
        ),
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
        borderRadius: BorderRadius.circular(Radii.lg + 4),
        border: Border.all(
            color: c.brand(100).withValues(alpha: c.isDark ? 0.6 : 1)),
      ),
      child: Row(
        children: [
          Icon(icon, color: c.brand(600), size: 20),
          const SizedBox(width: Space.md),
          Expanded(
            child:
                AppText(text, variant: TypeVariant.small, color: c.brand(800)),
          ),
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
    final t = ref.watch(translateProvider);
    final c = context.care;
    final async = ref.watch(cgVisitMedicalOrdersProvider(visitId));
    return async.when(
      loading: () => _Section(
        icon: LucideIcons.clipboardList,
        tint: c.feedback('info600'),
        title: t('p4Caregiver.detail.medicalOrders'),
        child: const Skeleton(height: 72),
      ),
      // No orders (or an absent endpoint) simply shows nothing.
      error: (_, _) => const SizedBox.shrink(),
      data: (orders) {
        if (orders.isEmpty) return const SizedBox.shrink();
        return Entrance(
          child: _Section(
            icon: LucideIcons.clipboardList,
            tint: c.feedback('info600'),
            title: t('p4Caregiver.detail.medicalOrdersCount',
                {'count': orders.length}),
            child: Column(
              children: [
                for (var i = 0; i < orders.length; i++) ...[
                  if (i > 0) const SizedBox(height: Space.sm),
                  _OrderCard(order: orders[i]),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});
  final MedicalOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((order.diagnosis ?? '').isNotEmpty) ...[
            _OrderLabel(
              icon: LucideIcons.stethoscope,
              tint: c.brand(600),
              text: t('p4Caregiver.detail.diagnosis'),
            ),
            const SizedBox(height: 4),
            AppText(order.diagnosis!, weight: AppFontWeight.semibold),
          ],
          if (order.medicines.isNotEmpty) ...[
            if ((order.diagnosis ?? '').isNotEmpty)
              const SizedBox(height: Space.md),
            _OrderLabel(
              icon: LucideIcons.pill,
              tint: c.brand(600),
              text: t('p4Caregiver.detail.medicines'),
            ),
            const SizedBox(height: Space.sm),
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
                          AppText(m.name,
                              weight: AppFontWeight.semibold, maxLines: 2),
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
            _OrderLabel(
              icon: LucideIcons.flaskConical,
              tint: c.feedback('info600'),
              text: t('p4Caregiver.detail.labTests'),
            ),
            const SizedBox(height: Space.sm),
            for (final t in order.labTests)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3, right: Space.sm),
                      child: Icon(LucideIcons.flaskConical,
                          size: 15, color: c.feedback('info600')),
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

/// A small coloured icon + uppercase-weight caption heading inside order cards.
class _OrderLabel extends StatelessWidget {
  const _OrderLabel(
      {required this.icon, required this.tint, required this.text});
  final IconData icon;
  final Color tint;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      children: [
        Icon(icon, size: 13, color: tint),
        const SizedBox(width: 5),
        AppText(text,
            variant: TypeVariant.caption,
            weight: AppFontWeight.bold,
            color: c.textMuted),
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
        Skeleton(height: 168, radius: 24),
        SizedBox(height: Space.xl),
        Skeleton(height: 96, radius: 20),
        SizedBox(height: Space.lg),
        Skeleton(height: 240, radius: 20),
      ],
    );
  }
}
