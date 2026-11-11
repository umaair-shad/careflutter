import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/shadows.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/map_embed.dart';
import '../../../shared/widgets/otp_field.dart';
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
const List<(VisitStatus, String)> _trackerSteps = [
  (VisitStatus.confirmed, 'Confirmed'),
  (VisitStatus.enRoute, 'En route'),
  (VisitStatus.checkedIn, 'Checked in'),
  (VisitStatus.inProgress, 'In progress'),
  (VisitStatus.completed, 'Completed'),
];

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

String _specialtyLabel(Specialty s) => switch (s) {
      Specialty.nursing => 'Nursing',
      Specialty.physiotherapy => 'Physiotherapy',
      Specialty.postSurgeryCare => 'Post-surgery care',
      Specialty.elderlyCare => 'Elderly care',
      Specialty.doctor => 'Doctor visit',
    };

String _relationLabel(PatientRelation r) =>
    r == PatientRelation.self ? 'Self' : 'Family member';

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
Future<void> _openMaps(BuildContext context, double lat, double lng) async {
  final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      AppToast.show(context, "Couldn't open maps", error: true);
    }
  } catch (_) {
    if (context.mounted) {
      AppToast.show(context, "Couldn't open maps", error: true);
    }
  }
}

({Color bg, Color fg, String label}) _chip(BuildContext ctx, VisitStatus s) {
  final c = ctx.care;
  switch (s) {
    case VisitStatus.completed:
      return (bg: c.brand(50), fg: c.brand(700), label: 'Completed');
    case VisitStatus.checkedOut:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: 'Checked out'
      );
    case VisitStatus.inProgress:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: 'In progress'
      );
    case VisitStatus.checkedIn:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: 'Checked in'
      );
    case VisitStatus.enRoute:
      return (bg: c.accent(50), fg: c.accent(700), label: 'En route');
    case VisitStatus.confirmed:
      return (
        bg: c.feedback('success50'),
        fg: c.feedback('success700'),
        label: 'Confirmed'
      );
    case VisitStatus.cancelled:
      return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: 'Cancelled');
    case VisitStatus.declined:
      return (bg: c.dangerSoft, fg: c.feedback('danger700'), label: 'Declined');
    case VisitStatus.requested:
      return (bg: c.accent(50), fg: c.accent(700), label: 'Requested');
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
        AppToast.show(context, "You're on your way");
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
        AppToast.show(context, 'Checked in');
      });

  Future<void> _checkOut() => _run(() async {
        final ok = await _confirm(
          title: 'Check out of this visit?',
          message: 'Confirm your location so the visit can be completed.',
          cta: 'Check out',
        );
        if (ok != true) return;
        await ref
            .read(caregiverApiProvider)
            .checkOut(_id, const CheckInInput(method: CheckMethod.gps));
        if (!mounted) return;
        _refresh();
        AppToast.show(context, 'Checked out');
      });

  Future<void> _addNote() => _run(() async {
        final summary = await _askNote();
        if (summary == null || summary.isEmpty) return;
        await ref.read(caregiverApiProvider).addVisitNote(_id, summary);
        if (!mounted) return;
        _refresh();
        AppToast.show(context, 'Visit note saved');
      });

  void _call() {
    // Audio call to the customer; the server resolves the callee from the
    // visit's other participant. Use the customer's name when loaded.
    final name = ref.read(cgVisitDetailProvider(_id)).value?.customer.fullName;
    ref.read(callControllerProvider.notifier).startCall(
          _id,
          peerName: (name == null || name.isEmpty) ? 'Customer' : name,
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
      AppToast.show(context, 'Prescription link copied');
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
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
      title: 'Visit details',
      showBack: true,
      scroll: false,
      padding: EdgeInsets.zero,
      trailing: IconButton(
        tooltip: 'Call customer',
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
    final v = detail.visit;
    final b = detail.booking;
    final terminal =
        v.status == VisitStatus.cancelled || v.status == VisitStatus.declined;

    return ListView(
      padding:
          const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xxl),
      children: [
        _HeaderCard(
          service: _specialtyLabel(b.serviceType),
          date: _fmtDate(v.scheduledDate),
          time: '${v.timeWindowStart} – ${v.timeWindowEnd}',
          status: v.status,
        ),
        const SizedBox(height: Space.xl),
        _Section(
          title: 'Patient',
          child: _PatientCard(patient: detail.patient, address: detail.address),
        ),
        if (detail.prescriptions.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          _Section(
            title: 'Prescriptions · ${detail.prescriptions.length}',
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
        ],
        if (!terminal) ...[
          const SizedBox(height: Space.lg),
          _Section(
            title: 'Status',
            child: _StepTracker(status: v.status, history: detail.statusHistory),
          ),
          if (v.status == VisitStatus.enRoute) ...[
            const SizedBox(height: Space.md),
            const _LiveShareChip(),
          ],
        ] else ...[
          const SizedBox(height: Space.lg),
          _NoticeCard(
            icon: LucideIcons.circleX,
            text: v.status == VisitStatus.cancelled
                ? 'This visit was cancelled.'
                : 'This visit was declined.',
          ),
        ],
        ..._actions(detail),
        if (detail.note != null) ...[
          const SizedBox(height: Space.lg),
          _Section(
            title: 'Visit note',
            child: _NoteCard(
              summary: detail.note!.summary,
              submittedAt: detail.note!.submittedAt,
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
    final status = detail.visit.status;
    final hasNote = detail.note != null;
    final buttons = <Widget>[];

    switch (status) {
      case VisitStatus.confirmed:
        buttons.add(AppButton(
          label: "I'm on my way",
          icon: LucideIcons.navigation,
          block: true,
          loading: _busy,
          onPressed: _busy ? null : _enRoute,
        ));
      case VisitStatus.enRoute:
        buttons.add(AppButton(
          label: 'Check in',
          icon: LucideIcons.logIn,
          block: true,
          loading: _busy,
          onPressed: _busy ? null : _checkIn,
        ));
      case VisitStatus.checkedIn:
      case VisitStatus.inProgress:
        buttons.add(AppButton(
          label: 'Check out',
          icon: LucideIcons.logOut,
          block: true,
          loading: _busy,
          onPressed: _busy ? null : _checkOut,
        ));
        if (!hasNote) {
          buttons.add(AppButton(
            label: 'Add visit note',
            icon: LucideIcons.filePen,
            variant: ButtonVariant.secondary,
            block: true,
            onPressed: _busy ? null : _addNote,
          ));
        }
      case VisitStatus.checkedOut:
        if (!hasNote) {
          buttons.add(AppButton(
            label: 'Add visit note',
            icon: LucideIcons.filePen,
            block: true,
            loading: _busy,
            onPressed: _busy ? null : _addNote,
          ));
        }
      case VisitStatus.requested:
        buttons.add(const _MutedCard(
          icon: LucideIcons.hourglass,
          text: 'Waiting for this visit to be confirmed.',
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
    final c = context.care;
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg)),
        title: AppText('Enter check-in code',
            variant: TypeVariant.lead, weight: AppFontWeight.bold),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppText('We sent a 6-digit code to $sentTo. Ask the customer for it.',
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
            child: AppText('Cancel',
                weight: AppFontWeight.semibold, color: c.textMuted),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: AppText('Check in',
                weight: AppFontWeight.bold, color: c.brand(700)),
          ),
        ],
      ),
    );
  }

  Future<String?> _askNote() {
    final c = context.care;
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg)),
        title: AppText('Add visit note',
            variant: TypeVariant.lead, weight: AppFontWeight.bold),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppText('Summarise what you did on this visit. This completes the '
                'visit.', variant: TypeVariant.small, color: c.textMuted),
            const SizedBox(height: Space.lg),
            AppTextField(
              hint: 'Observations, care given, follow-ups…',
              controller: controller,
              keyboardType: TextInputType.multiline,
              autofocus: true,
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
            onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: AppText('Save',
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
            child: AppText('Cancel',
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
  final VisitStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final st = _chip(context, status);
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

class _PatientCard extends StatelessWidget {
  const _PatientCard({required this.patient, required this.address});
  final PatientProfile patient;
  final Address address;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final ctx = <String>[
      _relationLabel(patient.relationship),
      if (address.city.isNotEmpty) address.city,
    ].join(' · ');
    final lat = double.tryParse(address.latitude);
    final lng = double.tryParse(address.longitude);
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
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child: Icon(LucideIcons.user, color: c.brand(700), size: 22),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(patient.name.isEmpty ? 'Patient' : patient.name,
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
              label: 'Navigate',
              icon: LucideIcons.navigation,
              variant: ButtonVariant.secondary,
              block: true,
              onPressed: () => _openMaps(context, lat, lng),
            ),
          ],
          if ((patient.medicalContext ?? '').isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText('Medical context',
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: c.brand(800)),
                  const SizedBox(height: 2),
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

class _PrescriptionRow extends StatelessWidget {
  const _PrescriptionRow({required this.doc, required this.onTap});
  final PrescriptionDocument doc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isPdf = doc.mimeType.contains('pdf');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: Container(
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
                  color: c.accent(50),
                  borderRadius: BorderRadius.circular(Radii.md)),
              child: Icon(
                  isPdf
                      ? LucideIcons.fileText
                      : LucideIcons.image,
                  color: c.accent(700),
                  size: 20),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppText(isPdf ? 'Prescription (PDF)' : 'Prescription',
                  weight: AppFontWeight.semibold, maxLines: 1),
            ),
            Icon(LucideIcons.copy, size: 18, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

class _StepTracker extends StatelessWidget {
  const _StepTracker({required this.status, required this.history});
  final VisitStatus status;
  final List<VisitStatusHistory> history;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final times = <VisitStatus, String>{};
    for (final h in history) {
      times[h.toStatus] = h.at;
    }
    final current = _rank(status);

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
              done: current > _rank(_trackerSteps[i].$1),
              active: current == _rank(_trackerSteps[i].$1),
              nextDone: i + 1 < _trackerSteps.length &&
                  current > _rank(_trackerSteps[i].$1),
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

/// A subtle pill shown while EN_ROUTE, signalling that the caregiver's position
/// is being streamed to the customer for the live ETA.
class _LiveShareChip extends StatelessWidget {
  const _LiveShareChip();

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
            AppText('Sharing live location',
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
        borderRadius: BorderRadius.circular(Radii.lg),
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
    final async = ref.watch(cgVisitMedicalOrdersProvider(visitId));
    return async.when(
      loading: () => const _Section(
        title: 'Medical orders',
        child: Skeleton(height: 72),
      ),
      // No orders (or an absent endpoint) simply shows nothing.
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

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(Space.lg),
      children: const [
        Skeleton(height: 96),
        SizedBox(height: Space.xl),
        Skeleton(height: 84),
        SizedBox(height: Space.lg),
        Skeleton(height: 220),
      ],
    );
  }
}
