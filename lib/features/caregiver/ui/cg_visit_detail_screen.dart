import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/emergency_services.dart';
import '../../../shared/widgets/map_embed.dart';
import '../../../shared/widgets/otp_field.dart';
import '../../../shared/widgets/pdf_share.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../../shared/widgets/document_viewer_sheet.dart';
import '../../auth/state/auth_controller.dart';
import '../../calling/call_controller.dart';
import '../data/caregiver_providers.dart';
import 'add_prescription_sheet.dart';
import 'cg_profile_screen.dart';
import 'customer_rating_report_section.dart';
import '../domain/booking.dart';
import '../domain/enums.dart';
import '../domain/medical_order.dart';
import '../domain/safety.dart';
import '../domain/visit.dart';

/// GET /caregiver/visits/:id, keyed by visit id.
final cgVisitDetailProvider = FutureProvider.autoDispose
    .family<CaregiverVisitDetail, String>((ref, id) {
      return ref.watch(caregiverApiProvider).getVisit(id);
    });

/// GET /caregiver/visits/:id/medical-orders, keyed by visit id.
final cgVisitMedicalOrdersProvider = FutureProvider.autoDispose
    .family<List<MedicalOrder>, String>((ref, id) {
      return ref.watch(caregiverApiProvider).listMedicalOrders(id);
    });

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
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

String _specialtyLabel(Translate t, Specialty s) => switch (s) {
  Specialty.nursing => t('p4Caregiver.service.nursing'),
  Specialty.physiotherapy => t('p4Caregiver.service.physiotherapy'),
  Specialty.postSurgeryCare => t('p4Caregiver.service.postSurgeryCare'),
  Specialty.elderlyCare => t('p4Caregiver.service.elderlyCare'),
  Specialty.doctor => t('p4Caregiver.service.doctor'),
};

String _relationLabel(Translate t, PatientRelation r) =>
    r == PatientRelation.self
    ? t('p4Caregiver.detail.self')
    : t('p4Caregiver.detail.familyMember');

/// Mirrors `_CashCard`'s own visibility rule so the list can reserve a gap
/// only when the card will actually render (no empty 2× spacing).
bool _hasCashCard(VisitStatus status, List<VisitPaymentSummary> payments) =>
    (status == VisitStatus.checkedIn ||
        status == VisitStatus.inProgress ||
        status == VisitStatus.checkedOut ||
        status == VisitStatus.completed) &&
    payments.any(
      (p) =>
          p.method == PaymentMethod.cash &&
          (p.status == PaymentStatus.pending || p.status == PaymentStatus.paid),
    );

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
  BuildContext context,
  Translate t,
  double lat,
  double lng,
) async {
  final uri = Uri.parse(
    'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
  );
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      AppToast.show(
        context,
        t('p4Caregiver.detail.couldntOpenMaps'),
        error: true,
      );
    }
  } catch (_) {
    if (context.mounted) {
      AppToast.show(
        context,
        t('p4Caregiver.detail.couldntOpenMaps'),
        error: true,
      );
    }
  }
}

({Color bg, Color fg, String label}) _chip(
  BuildContext ctx,
  Translate t,
  VisitStatus s,
) {
  final c = ctx.care;
  switch (s) {
    case VisitStatus.completed:
      return (
        bg: c.feedback('success600'),
        fg: Colors.white,
        label: t('p4Caregiver.status.completed'),
      );
    case VisitStatus.checkedOut:
      return (
        bg: c.brand(700),
        fg: Colors.white,
        label: t('p4Caregiver.status.checkedOut'),
      );
    case VisitStatus.inProgress:
      return (
        bg: c.brand(700),
        fg: Colors.white,
        label: t('p4Caregiver.status.inProgress'),
      );
    case VisitStatus.checkedIn:
      return (
        bg: c.brand(700),
        fg: Colors.white,
        label: t('p4Caregiver.status.checkedIn'),
      );
    case VisitStatus.enRoute:
      return (
        bg: c.accent(600),
        fg: Colors.white,
        label: t('p4Caregiver.status.enRoute'),
      );
    case VisitStatus.confirmed:
      return (
        bg: c.brand(50),
        fg: c.brand(700),
        label: t('p4Caregiver.status.confirmed'),
      );
    case VisitStatus.cancelled:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.cancelled'),
      );
    case VisitStatus.declined:
      return (
        bg: c.dangerSoft,
        fg: c.feedback('danger700'),
        label: t('p4Caregiver.status.declined'),
      );
    case VisitStatus.requested:
      return (
        bg: c.accent(50),
        fg: c.accent(700),
        label: t('p4Caregiver.status.requested'),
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
  int _tab = 0;
  double? _myLat;
  double? _myLng;

  /// Live-location sharing while EN_ROUTE: a periodic GPS post to the backend,
  /// which derives the customer's ETA. Null when not sharing.
  Timer? _shareTimer;

  /// Guards the one-time reconcile for a status that is already resolved on the
  /// first build (the listener only fires on subsequent changes).
  bool _syncedInitial = false;

  @override
  void initState() {
    super.initState();
    _loadMyLocation();
  }

  Future<void> _loadMyLocation() async {
    final loc = await ref.read(locationServiceProvider).current();
    if (!mounted || loc == null) return;
    setState(() {
      _myLat = loc.lat;
      _myLng = loc.lng;
    });
  }

  String get _id => widget.visitId;

  Translate get _t => ref.read(translateProvider);

  void _refresh() {
    ref.invalidate(cgVisitDetailProvider(_id));
    ref.invalidate(caregiverHasLiveVisitProvider);
    ref.invalidate(caregiverUpcomingVisitsCountProvider);
  }

  /// Begins posting the caregiver's position every ~12s (idempotent), firing an
  /// immediate fix so the customer's ETA appears without waiting a full tick.
  void _startSharing() {
    if (_shareTimer != null) return;
    _postLocation();
    _shareTimer = Timer.periodic(
      const Duration(seconds: 12),
      (_) => _postLocation(),
    );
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

  Future<void> _enRoute(CaregiverVisitDetail detail) => _run(() async {
    final win = checkVisitTravelWindow(
      scheduledDate: detail.visit.scheduledDate,
      timeWindowStart: detail.visit.timeWindowStart,
      timeWindowEnd: detail.visit.timeWindowEnd,
      isImmediate: detail.booking.isImmediate,
    );
    if (!win.canStart) {
      if (!mounted) return;
      AppToast.show(
        context,
        _t('p4Caregiver.detail.tooEarlyToTravel'),
        error: true,
      );
      return;
    }
    await ref.read(caregiverApiProvider).enRoute(_id);
    if (!mounted) return;
    // Start sharing straight away (immediate fix) — the reload below will
    // also keep it running via the status listener.
    _startSharing();
    _refresh();
    AppToast.show(context, _t('p4Caregiver.detail.onMyWayToast'));
  });

  Future<void> _cancelConfirmedBooking(CaregiverVisitDetail detail) async {
    final reasonCtrl = TextEditingController();
    final t = _t;
    final confirmed = await showAppSheet<bool>(
      context: context,
      title: t('p4Caregiver.detail.cancelBookingTitle'),
      subtitle: t('p4Caregiver.detail.cancelBookingSubtitle'),
      body: (_) => AppTextField(
        label: t('p4Caregiver.detail.cancelReasonLabel'),
        hint: t('p4Caregiver.detail.cancelReasonHint'),
        controller: reasonCtrl,
        maxLines: 3,
      ),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: AppButton(
              label: t('p4Caregiver.detail.keepVisit'),
              variant: ButtonVariant.secondary,
              onPressed: () => Navigator.of(sheetCtx).pop(false),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppButton(
              label: t('p4Caregiver.detail.confirmCancelBooking'),
              variant: ButtonVariant.danger,
              onPressed: () => Navigator.of(sheetCtx).pop(true),
            ),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await ref.read(caregiverApiProvider).cancelBooking(
            detail.booking.id,
            reason: reason.isEmpty ? null : reason,
          );
      if (!mounted) return;
      _refresh();
      AppToast.show(context, t('p4Caregiver.detail.cancelledBookingToast'));
    });
  }

  /// Offers both arrival methods: the family's OTP, or a doorstep GPS fix.
  Future<void> _checkIn() async {
    if (_busy) return;
    final method = await showModalBottomSheet<CheckMethod>(
      context: context,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => const _CheckInChooserSheet(),
    );
    if (method == CheckMethod.otp) {
      await _checkInOtp();
    } else if (method == CheckMethod.gps) {
      await _checkInGps();
    }
  }

  /// OTP check-in: a code is SMSed to the customer; the caregiver enters it here.
  Future<void> _checkInOtp() => _run(() async {
    final api = ref.read(caregiverApiProvider);
    final sent = await api.checkInOtp(_id);
    if (!mounted) return;
    final code = await _askOtp(sentTo: sent.sentTo);
    if (code == null || code.isEmpty) return;
    await api.checkIn(_id, CheckInInput(method: CheckMethod.otp, code: code));
    if (!mounted) return;
    _refresh();
    AppToast.show(context, _t('p4Caregiver.detail.checkedInToast'));
  });

  /// GPS check-in: take a single fix and post it with the GPS method, so the
  /// backend records the doorstep arrival without an OTP.
  Future<void> _checkInGps() => _run(() async {
    LocationFailure? fail;
    final loc = await ref
        .read(locationServiceProvider)
        .current(onError: (f) => fail = f);
    if (!mounted) return;
    if (loc == null) {
      AppToast.show(
        context,
        fail?.message ?? _t('p4CgVisit.checkIn.gpsFailed'),
        error: true,
      );
      return;
    }
    await ref
        .read(caregiverApiProvider)
        .checkIn(
          _id,
          CheckInInput(
            method: CheckMethod.gps,
            lat: loc.lat,
            lng: loc.lng,
            accuracy: loc.accuracy,
          ),
        );
    if (!mounted) return;
    _refresh();
    AppToast.show(context, _t('p4CgVisit.checkIn.checkedInGps'));
  });

  void _sos() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _SosSheet(visitId: _id),
    );
  }

  void _reportIssue() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _ReportSheet(visitId: _id),
    );
  }

  void _raiseDispute() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _DisputeSheet(visitId: _id),
    );
  }

  Future<void> _checkOut() async {
    final ok = await _confirm(
      title: _t('p4Caregiver.detail.checkOutTitle'),
      message: _t('p4Caregiver.detail.checkOutMessage'),
      cta: _t('p4Caregiver.detail.checkOut'),
    );
    if (ok != true) return;
    await _run(() async {
      // Check-out is geofenced on the server too, so it needs a fresh fix —
      // posting only the method is rejected as "GPS check-out requires lat and lng".
      LocationFailure? fail;
      final loc = await ref
          .read(locationServiceProvider)
          .current(onError: (f) => fail = f);
      if (!mounted) return;
      if (loc == null) {
        AppToast.show(
          context,
          fail?.message ?? _t('p4CgVisit.checkIn.gpsFailed'),
          error: true,
        );
        return;
      }
      await ref
          .read(caregiverApiProvider)
          .checkOut(
            _id,
            CheckInInput(
              method: CheckMethod.gps,
              lat: loc.lat,
              lng: loc.lng,
              accuracy: loc.accuracy,
            ),
          );
      if (!mounted) return;
      _refresh();
      AppToast.show(context, _t('p4Caregiver.detail.checkedOutToast'));
    });
  }

  // Ask first, then run: keeping the prompt outside `_run` means the page's
  // primary button doesn't sit spinning while the sheet is open.
  Future<void> _addNote() async {
    final summary = await _askNote();
    if (summary == null || summary.isEmpty) return;
    await _run(() async {
      await ref.read(caregiverApiProvider).addVisitNote(_id, summary);
      if (!mounted) return;
      _refresh();
      AppToast.show(context, _t('p4Caregiver.detail.noteSaved'));
    });
  }

  void _message(CustomerRef customer) {
    if (customer.id.isEmpty) return;
    context.push(
      '/chat/thread/${customer.id}',
      extra: customer.fullName.isEmpty
          ? _t('p4Caregiver.detail.customer')
          : customer.fullName,
    );
  }

  void _openFullMap(double lat, double lng, bool showRoute) {
    final h = (MediaQuery.of(context).size.height * 0.65).clamp(380.0, 580.0);
    showAppSheet<void>(
      context: context,
      title: 'Patient location',
      body: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MapEmbed(
            lat: showRoute ? _myLat! : lat,
            lng: showRoute ? _myLng! : lng,
            destLat: showRoute ? lat : null,
            destLng: showRoute ? lng : null,
            originLabel: showRoute ? 'You' : 'Patient',
            destLabel: 'Patient',
            height: h,
            radius: Radii.lg,
            interactive: true,
          ),
          const SizedBox(height: Space.md),
          AppButton(
            label: 'Directions',
            icon: LucideIcons.navigation,
            variant: ButtonVariant.secondary,
            block: true,
            onPressed: () => _openMaps(context, _t, lat, lng),
          ),
        ],
      ),
    );
  }

  void _call() {
    // Audio call to the customer; the server resolves the callee from the
    // visit's other participant. Use the customer's name when loaded.
    final name = ref.read(cgVisitDetailProvider(_id)).value?.customer.fullName;
    ref
        .read(callControllerProvider.notifier)
        .startCall(
          _id,
          peerName: (name == null || name.isEmpty)
              ? _t('p4Caregiver.detail.customer')
              : name,
        );
  }

  /// Opens the prescription properly: images render in an in-app zoomable
  /// viewer; anything else (PDFs) hands off to the browser. Copying the link
  /// stays available as a fallback rather than being the only behaviour.
  Future<void> _openPrescription(PrescriptionDocument doc) async {
    try {
      final link = await ref
          .read(caregiverApiProvider)
          .prescriptionUrl(doc.bookingId, doc.id);
      if (!mounted) return;
      await DocumentViewerSheet.show(
        context: context,
        title: _t('p4Caregiver.detail.prescription'),
        subtitle: 'Booking ID: ${doc.bookingId}',
        fileUrl: link.url,
        isPdf: doc.mimeType.contains('pdf') || link.url.endsWith('.pdf'),
      );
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
    final terminal = initialStatus == VisitStatus.cancelled ||
        initialStatus == VisitStatus.declined;
    return AppScreen(
      title: t('p4Caregiver.detail.title'),
      showBack: true,
      scroll: false,
      padding: EdgeInsets.zero,
      trailing: terminal
          ? null
          : IconButton(
              tooltip: 'Emergency SOS',
              onPressed: _sos,
              icon: Icon(
                LucideIcons.siren,
                color: context.care.feedback('danger600'),
              ),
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
    final c = context.care;
    final v = detail.visit;
    final b = detail.booking;
    final terminal =
        v.status == VisitStatus.cancelled || v.status == VisitStatus.declined;
    final profile = ref.watch(caregiverProfileProvider).asData?.value;
    final isDoctor = (profile != null)
        ? profile.profile.specialty == Specialty.doctor
        : b.serviceType == Specialty.doctor;

    final heroMeta = <String>[
      _relationLabel(t, detail.patient.relationship),
      if (detail.address.city.isNotEmpty) detail.address.city,
    ].join(' · ');

    final lat = double.tryParse(detail.address.latitude);
    final lng = double.tryParse(detail.address.longitude);
    final hasCoords = lat != null && lng != null && lat != 0 && lng != 0;
    final showRoute = hasCoords &&
        _myLat != null &&
        _myLng != null &&
        ((_myLat! - lat).abs() > 0.0002 || (_myLng! - lng).abs() > 0.0002);

    return RefreshIndicator(
      color: c.brand(700),
      onRefresh: () async {
        ref.invalidate(cgVisitDetailProvider(_id));
        ref.invalidate(cgVisitMedicalOrdersProvider(_id));
        await ref.read(cgVisitDetailProvider(_id).future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.lg,
          Space.lg,
          Space.xxl,
        ),
        children: [
          Entrance(
            child: _HeroHeader(
              patientName: detail.patient.name.isEmpty
                  ? t('p4Caregiver.detail.patientFallback')
                  : detail.patient.name,
              service: _specialtyLabel(t, b.serviceType),
              meta: heroMeta,
              date: _fmtDate(v.scheduledDate),
              time: formatTimeRange12(v.timeWindowStart, v.timeWindowEnd),
              fee: _rupees(b.rateSnapshot),
              status: v.status,
              onCall: (!terminal &&
                      b.status == CaregiverBookingStatus.confirmed &&
                      v.status != VisitStatus.completed)
                  ? _call
                  : null,
              onMessage: () => _message(detail.customer),
            ),
          ),
          const SizedBox(height: Space.lg),
          Segmented<int>(
            value: _tab,
            options: const [
              SegmentOption(0, 'Overview'),
              SegmentOption(1, 'Records'),
              SegmentOption(2, 'Details'),
            ],
            onChanged: (next) => setState(() => _tab = next),
          ),
          const SizedBox(height: Space.lg),

          if (_tab == 0) ...[
            // Primary lifecycle CTA(s) right at top of Visit tab
            ..._actions(detail),
            if (!terminal) ...[
              const SizedBox(height: Space.lg),
              Entrance(
                child: _Section(
                  icon: LucideIcons.listChecks,
                  tint: c.brand(600),
                  title: t('p4Caregiver.detail.status'),
                  child: _StepTracker(
                    status: v.status,
                    history: detail.statusHistory,
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: Space.lg),
              Entrance(
                child: _NoticeCard(
                  icon: LucideIcons.circleX,
                  text: v.status == VisitStatus.cancelled
                      ? t('p4Caregiver.detail.cancelledNotice')
                      : t('p4Caregiver.detail.declinedNotice'),
                ),
              ),
            ],
            if (_hasCashCard(v.status, detail.payments)) ...[
              const SizedBox(height: Space.lg),
              Entrance(
                child: _CashCard(
                  visitId: _id,
                  status: v.status,
                  payments: detail.payments,
                ),
              ),
            ],
            if (detail.note != null) ...[
              const SizedBox(height: Space.lg),
              Entrance(
                child: _Section(
                  icon: LucideIcons.filePen,
                  tint: c.feedback('success600'),
                  title: t('p4Caregiver.detail.visitNote'),
                  child: _NoteCard(
                    summary: detail.note!.summary,
                    submittedAt: detail.note!.submittedAt,
                  ),
                ),
              ),
            ],
          ] else if (_tab == 1) ...[
            if ((detail.patient.medicalContext ?? '').isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.xl),
                  border: Border.all(
                    color: c.brand(200).withValues(alpha: c.isDark ? 0.6 : 1),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.heartPulse,
                            size: 16, color: c.brand(700)),
                        const SizedBox(width: 6),
                        AppText(
                          t('p4Caregiver.detail.medicalContext'),
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: c.brand(800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    AppText(
                      detail.patient.medicalContext!,
                      variant: TypeVariant.small,
                      color: c.brand(800),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.lg),
            ],
            if (detail.prescriptions.isNotEmpty) ...[
              _Section(
                icon: LucideIcons.fileText,
                tint: c.accent(600),
                title: t('p4Caregiver.detail.prescriptions', {
                  'count': detail.prescriptions.length,
                }),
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
              const SizedBox(height: Space.lg),
            ],
            CustomerRatingReportSection(
              customerId: detail.customer.id,
              customerName: detail.customer.fullName,
              visitId: _id,
              canRate: v.status == VisitStatus.completed ||
                  v.status == VisitStatus.checkedOut,
            ),
            const SizedBox(height: Space.lg),
            _MedicalOrders(
              visitId: _id,
              canAdd: isDoctor,
              patientName: detail.patient.name,
              doctorName:
                  ref.watch(authControllerProvider.select((s) => s.me?.fullName)) ??
                  '',
              doctorLicense: profile?.profile.licenseNumber ?? '',
            ),
            const SizedBox(height: Space.lg),
            _Section(
              icon: LucideIcons.filePen,
              tint: c.feedback('success600'),
              title: t('p4Caregiver.detail.visitNote'),
              trailing: (detail.note == null &&
                      (v.status == VisitStatus.checkedIn ||
                          v.status == VisitStatus.inProgress ||
                          v.status == VisitStatus.checkedOut))
                  ? InkWell(
                      onTap: _busy ? null : _addNote,
                      borderRadius: BorderRadius.circular(Radii.sm),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.xs,
                          vertical: Space.xs,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.plusCircle,
                              size: 15,
                              color: c.brand(700),
                            ),
                            const SizedBox(width: 4),
                            AppText(
                              'Add note',
                              variant: TypeVariant.small,
                              weight: AppFontWeight.bold,
                              color: c.brand(700),
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
              child: detail.note != null
                  ? _NoteCard(
                      summary: detail.note!.summary,
                      submittedAt: detail.note!.submittedAt,
                    )
                  : PremiumCard(
                      padding: const EdgeInsets.all(Space.md),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: c.surfaceMuted,
                              borderRadius: BorderRadius.circular(Radii.md),
                            ),
                            child: Icon(
                              LucideIcons.filePen,
                              size: 19,
                              color: c.textMuted,
                            ),
                          ),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppText(
                                  'Visit note not submitted',
                                  variant: TypeVariant.small,
                                  weight: AppFontWeight.bold,
                                  color: c.text,
                                ),
                                const SizedBox(height: 2),
                                AppText(
                                  'Submit a clinical visit note after check-out to complete this visit.',
                                  variant: TypeVariant.caption,
                                  color: c.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ] else ...[
            _Section(
              icon: LucideIcons.calendarDays,
              tint: c.brand(600),
              title: 'Schedule',
              child: _ScheduleInfoCard(
                date: _fmtDate(v.scheduledDate),
                time: formatTimeRange12(v.timeWindowStart, v.timeWindowEnd),
                type: b.type == BookingType.recurring
                    ? 'Recurring'
                    : 'Single visit',
                fee: _rupees(b.rateSnapshot),
              ),
            ),
            const SizedBox(height: Space.lg),
            _Section(
              icon: LucideIcons.user,
              tint: c.brand(600),
              title: t('p4Caregiver.detail.patient'),
              child: _PatientInfoCard(
                patient: detail.patient,
                city: detail.address.city,
              ),
            ),
            const SizedBox(height: Space.lg),
            _Section(
              icon: LucideIcons.mapPin,
              tint: c.brand(600),
              title: 'Location & route',
              child: _LocationMapCard(
                address: detail.address,
                myLat: showRoute ? _myLat : null,
                myLng: showRoute ? _myLng : null,
                onExpandMap: hasCoords
                    ? () => _openFullMap(lat, lng, showRoute)
                    : null,
              ),
            ),
            if (!terminal) ...[
              const SizedBox(height: Space.lg),
              _Section(
                icon: LucideIcons.shieldAlert,
                tint: c.feedback('danger600'),
                title: t('p4CgVisit.safety.section'),
                child: _SafetyActions(
                  onSos: _sos,
                  onReport: _reportIssue,
                  onDispute: _raiseDispute,
                ),
              ),
            ],
          ],
          SizedBox(height: MediaQuery.of(context).padding.bottom),
        ],
      ),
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
        final win = checkVisitTravelWindow(
          scheduledDate: detail.visit.scheduledDate,
          timeWindowStart: detail.visit.timeWindowStart,
          timeWindowEnd: detail.visit.timeWindowEnd,
          isImmediate: detail.booking.isImmediate,
        );
        buttons.add(
          AppButton(
            label: t('p4Caregiver.detail.onMyWay'),
            icon: LucideIcons.navigation,
            block: true,
            loading: _busy,
            onPressed: (_busy || !win.canStart) ? null : () => _enRoute(detail),
          ),
        );
        if (!win.canStart) {
          buttons.add(
            _MutedCard(
              icon: LucideIcons.clock,
              text: t('p4Caregiver.detail.tooEarlyToTravel'),
            ),
          );
        }
        buttons.add(
          AppButton(
            label: t('p4Caregiver.detail.cancelBookingAction'),
            icon: LucideIcons.x,
            variant: ButtonVariant.secondary,
            block: true,
            onPressed: _busy ? null : () => _cancelConfirmedBooking(detail),
          ),
        );
      case VisitStatus.enRoute:
        buttons.add(
          AppButton(
            label: t('p4Caregiver.detail.checkIn'),
            icon: LucideIcons.logIn,
            block: true,
            loading: _busy,
            onPressed: _busy ? null : _checkIn,
          ),
        );
        buttons.add(
          AppButton(
            label: t('p4Caregiver.detail.cancelBookingAction'),
            icon: LucideIcons.x,
            variant: ButtonVariant.dangerOutline,
            block: true,
            onPressed: _busy ? null : () => _cancelConfirmedBooking(detail),
          ),
        );
      case VisitStatus.checkedIn:
      case VisitStatus.inProgress:
        buttons.add(
          AppButton(
            label: t('p4Caregiver.detail.checkOut'),
            icon: LucideIcons.logOut,
            block: true,
            loading: _busy,
            onPressed: _busy ? null : _checkOut,
          ),
        );
        if (!hasNote) {
          buttons.add(
            AppButton(
              label: t('p4Caregiver.detail.addVisitNote'),
              icon: LucideIcons.filePen,
              variant: ButtonVariant.secondary,
              block: true,
              onPressed: _busy ? null : _addNote,
            ),
          );
        }
      case VisitStatus.checkedOut:
        if (!hasNote) {
          buttons.add(
            AppButton(
              label: t('p4Caregiver.detail.addVisitNote'),
              icon: LucideIcons.filePen,
              block: true,
              loading: _busy,
              onPressed: _busy ? null : _addNote,
            ),
          );
        }
      case VisitStatus.requested:
        buttons.add(
          _MutedCard(
            icon: LucideIcons.hourglass,
            text: t('p4Caregiver.detail.waitingConfirm'),
          ),
        );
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
    final controller = TextEditingController();
    return showAppSheet<String>(
      context: context,
      title: t('p4Caregiver.detail.enterCode'),
      subtitle: t('p4Caregiver.detail.codeSent', {'sentTo': sentTo}),
      body: (sheetCtx) => OtpField(
        controller: controller,
        onCompleted: (code) => Navigator.of(sheetCtx).pop(code),
      ),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: AppButton(
              label: t('p4Caregiver.detail.cancel'),
              variant: ButtonVariant.secondary,
              onPressed: () => Navigator.of(sheetCtx).pop(),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppButton(
              label: t('p4Caregiver.detail.checkIn'),
              variant: ButtonVariant.primary,
              onPressed: () =>
                  Navigator.of(sheetCtx).pop(controller.text.trim()),
            ),
          ),
        ],
      ),
    );
  }

  Future<String?> _askNote() {
    // The web gates completion on a verified payment; surface the same warning.
    final paid =
        ref
            .read(cgVisitDetailProvider(_id))
            .value
            ?.payments
            .any((p) => p.status == PaymentStatus.paid) ??
        false;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.care.scrim,
      builder: (_) => _NoteSheet(paid: paid),
    );
  }

  Future<bool?> _confirm({
    required String title,
    required String message,
    required String cta,
  }) {
    return showAppSheet<bool>(
      context: context,
      title: title,
      subtitle: message,
      body: (_) => const SizedBox.shrink(),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: AppButton(
              label: _t('p4Caregiver.detail.cancel'),
              variant: ButtonVariant.secondary,
              onPressed: () => Navigator.of(sheetCtx).pop(false),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppButton(
              label: cta,
              variant: ButtonVariant.primary,
              onPressed: () => Navigator.of(sheetCtx).pop(true),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean unified top hero card matching Customer BookingDetail: Patient avatar,
/// name, service, vivid status badge, date & 12-hour time, and Call / Message.
class _HeroHeader extends ConsumerWidget {
  const _HeroHeader({
    required this.patientName,
    required this.service,
    required this.meta,
    required this.date,
    required this.time,
    required this.fee,
    required this.status,
    required this.onMessage,
    this.onCall,
  });

  final String patientName;
  final String service;
  final String meta;
  final String date;
  final String time;
  final String fee;
  final VisitStatus status;
  final VoidCallback onMessage;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final st = _chip(context, t, status);

    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Avatar(name: patientName, size: 50),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(
                      patientName,
                      variant: TypeVariant.body,
                      weight: AppFontWeight.extrabold,
                      color: c.text,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 2),
                    AppText(
                      meta.isEmpty ? service : '$service · $meta',
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: st.bg,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: AppText(
                  st.label,
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: st.fg,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm + 2),
            child: Divider(height: 1, thickness: 1, color: c.border),
          ),
          Row(
            children: [
              Icon(LucideIcons.calendarDays, size: 14, color: c.brand(700)),
              const SizedBox(width: 6),
              Expanded(
                child: AppText(
                  '$date · $time',
                  variant: TypeVariant.small,
                  weight: AppFontWeight.semibold,
                  color: c.text,
                  numeric: true,
                  maxLines: 2,
                ),
              ),
              const SizedBox(width: Space.sm),
              AppText(
                fee,
                variant: TypeVariant.body,
                weight: AppFontWeight.extrabold,
                color: c.brand(700),
                numeric: true,
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              if (onCall != null) ...[
                Expanded(
                  child: AppButton(
                    label: 'Call',
                    icon: LucideIcons.phone,
                    variant: ButtonVariant.secondary,
                    onPressed: onCall,
                  ),
                ),
                const SizedBox(width: Space.sm),
              ],
              Expanded(
                child: AppButton(
                  label: 'Message',
                  icon: LucideIcons.messageCircle,
                  variant: ButtonVariant.primary,
                  onPressed: onMessage,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScheduleInfoCard extends StatelessWidget {
  const _ScheduleInfoCard({
    required this.date,
    required this.time,
    required this.type,
    required this.fee,
  });

  final String date;
  final String time;
  final String type;
  final String fee;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final rows = [
      (icon: LucideIcons.calendarDays, label: 'Date', value: date),
      (icon: LucideIcons.clock, label: 'Time window', value: time),
      (icon: LucideIcons.repeat, label: 'Type', value: type),
      (icon: LucideIcons.banknote, label: 'Visit fee', value: fee),
    ];
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: Space.md),
            Row(
              children: [
                _IconChip(icon: rows[i].icon, tint: c.brand(600), size: 38),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        rows[i].label,
                        variant: TypeVariant.caption,
                        color: c.textMuted,
                      ),
                      const SizedBox(height: 1),
                      AppText(
                        rows[i].value,
                        weight: AppFontWeight.bold,
                        numeric: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PatientInfoCard extends ConsumerWidget {
  const _PatientInfoCard({required this.patient, required this.city});
  final PatientProfile patient;
  final String city;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final ctx = <String>[
      _relationLabel(t, patient.relationship),
      if (city.isNotEmpty) city,
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Avatar(
            name: patient.name.isEmpty
                ? t('p4Caregiver.detail.patientFallback')
                : patient.name,
            size: 46,
          ),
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
                  weight: AppFontWeight.bold,
                  maxLines: 1,
                ),
                if (ctx.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  AppText(
                    ctx,
                    variant: TypeVariant.small,
                    color: c.textMuted,
                    maxLines: 2,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationMapCard extends ConsumerWidget {
  const _LocationMapCard({
    required this.address,
    this.myLat,
    this.myLng,
    this.onExpandMap,
  });
  final Address address;
  final double? myLat;
  final double? myLng;
  final VoidCallback? onExpandMap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final lat = double.tryParse(address.latitude);
    final lng = double.tryParse(address.longitude);
    final hasCoords = lat != null && lng != null && lat != 0 && lng != 0;

    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (address.addressLine.isNotEmpty) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.mapPin, size: 16, color: c.brand(700)),
                const SizedBox(width: 6),
                Expanded(
                  child: AppText(
                    address.addressLine,
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: c.text,
                    maxLines: null,
                  ),
                ),
              ],
            ),
          ],
          if (hasCoords) ...[
            if (address.addressLine.isNotEmpty) const SizedBox(height: Space.md),
            MapEmbed(
              lat: (myLat != null && myLng != null) ? myLat! : lat,
              lng: (myLat != null && myLng != null) ? myLng! : lng,
              destLat: (myLat != null && myLng != null) ? lat : null,
              destLng: (myLat != null && myLng != null) ? lng : null,
              originLabel: (myLat != null && myLng != null) ? 'You' : 'Patient',
              destLabel: 'Patient',
              height: 210,
              radius: Radii.lg,
              interactive: false,
              onExpand: onExpandMap,
            ),
            const SizedBox(height: Space.md),
            Row(
              children: [
                if (onExpandMap != null) ...[
                  Expanded(
                    child: AppButton(
                      label: 'Expand',
                      icon: LucideIcons.maximize2,
                      variant: ButtonVariant.secondary,
                      onPressed: onExpandMap,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                ],
                Expanded(
                  child: AppButton(
                    label: 'Directions',
                    icon: LucideIcons.navigation,
                    variant: ButtonVariant.secondary,
                    onPressed: () => _openMaps(context, t, lat, lng),
                  ),
                ),
              ],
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
              weight: AppFontWeight.semibold,
              maxLines: 1,
            ),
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
        horizontal: Space.md,
        vertical: Space.sm,
      ),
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
              nextDone:
                  i + 1 < _trackerSteps.length &&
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
    // green = finished, teal = happening now, grey = still ahead.
    final doneColor = c.feedback('success700');
    final activeColor = c.brand(700);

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
                        : (done
                              ? doneColor
                              : active
                              ? activeColor
                              : c.border),
                  ),
                ),
                _Dot(done: done, active: active),
                Expanded(
                  child: Container(
                    width: 2.5,
                    color: isLast
                        ? Colors.transparent
                        : (nextDone ? doneColor : c.border),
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
                        horizontal: Space.md,
                        vertical: Space.sm,
                      )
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
                    AppText(
                      label,
                      weight: reached
                          ? AppFontWeight.bold
                          : AppFontWeight.medium,
                      color: active
                          ? activeColor
                          : (done ? doneColor : c.textMuted),
                    ),
                    if (at != null) ...[
                      const SizedBox(height: 1),
                      AppText(
                        _fmtDateTime(at!),
                        variant: TypeVariant.caption,
                        color: active
                            ? activeColor
                            : (done ? doneColor : c.textMuted),
                      ),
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
    final doneColor = c.feedback('success700');
    final brand = c.brand(700);
    if (done) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: doneColor, shape: BoxShape.circle),
        child: Icon(LucideIcons.check, size: 13, color: c.onPrimary),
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
          decoration: BoxDecoration(
            color: c.isDark ? c.brand(950) : c.onPrimary,
            shape: BoxShape.circle,
          ),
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
    this.trailing,
  });
  final String title;
  final Widget child;
  final IconData? icon;
  final Color? tint;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Row(
            children: [
              if (icon != null) ...[
                _IconChip(icon: icon!, tint: tint ?? c.brand(600), size: 30),
                const SizedBox(width: Space.sm + 2),
              ],
              Expanded(
                child: AppText(
                  title,
                  variant: TypeVariant.body,
                  weight: AppFontWeight.extrabold,
                  color: c.text,
                ),
              ),
              ?trailing,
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
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The note itself sits in a soft mint panel at comfortable reading size.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: AppText(summary, variant: TypeVariant.body, color: c.text),
          ),
          if (submittedAt.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Icon(LucideIcons.clock, size: 13, color: c.textMuted),
                const SizedBox(width: 5),
                AppText(
                  _fmtDateTime(submittedAt),
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                ),
              ],
            ),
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
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.feedback('danger200')),
      ),
      child: Row(
        children: [
          Icon(icon, color: c.feedback('danger700'), size: 20),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(
              text,
              variant: TypeVariant.small,
              color: c.feedback('danger700'),
            ),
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
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(
          color: c.brand(100).withValues(alpha: c.isDark ? 0.6 : 1),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: c.brand(600), size: 20),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(
              text,
              variant: TypeVariant.small,
              color: c.brand(800),
            ),
          ),
        ],
      ),
    );
  }
}

class _MedicalOrders extends ConsumerWidget {
  const _MedicalOrders({
    required this.visitId,
    this.canAdd = true,
    this.patientName = '',
    this.doctorName = '',
    this.doctorLicense = '',
  });
  final String visitId;
  final bool canAdd;
  final String patientName;
  final String doctorName;
  final String doctorLicense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final async = ref.watch(cgVisitMedicalOrdersProvider(visitId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          icon: LucideIcons.clipboardList,
          tint: c.feedback('info600'),
          title: t('p4Caregiver.detail.medicalOrders'),
          trailing: canAdd
              ? InkWell(
                  onTap: () {
                    AddPrescriptionSheet.show(
                      context: context,
                      visitId: visitId,
                      onCreated: () =>
                          ref.invalidate(cgVisitMedicalOrdersProvider(visitId)),
                    );
                  },
                  borderRadius: BorderRadius.circular(Radii.sm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.xs,
                      vertical: Space.xs,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.plusCircle,
                          size: 15,
                          color: c.brand(700),
                        ),
                        const SizedBox(width: 4),
                        AppText(
                          t('p4Caregiver.detail.addPrescription'),
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: c.brand(700),
                        ),
                      ],
                    ),
                  ),
                )
              : null,
          child: async.when(
            loading: () => const Skeleton(height: 72),
            error: (_, _) => const SizedBox.shrink(),
            data: (orders) {
              if (orders.isEmpty) {
                return PremiumCard(
                  padding: const EdgeInsets.all(Space.md),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: canAdd ? c.brand(50) : c.surfaceMuted,
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Icon(
                          canAdd
                              ? LucideIcons.stethoscope
                              : LucideIcons.fileLock2,
                          size: 20,
                          color: canAdd ? c.brand(700) : c.textMuted,
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText(
                              canAdd
                                  ? t('p4Caregiver.detail.noPrescriptions')
                                  : t('p4Caregiver.detail.doctorOnly'),
                              variant: TypeVariant.small,
                              weight: AppFontWeight.bold,
                              color: canAdd ? c.text : c.textMuted,
                            ),
                            const SizedBox(height: 2),
                            AppText(
                              canAdd
                                  ? t('p4Caregiver.detail.noPrescriptionsText')
                                  : t('p4Caregiver.detail.doctorOnlyText'),
                              variant: TypeVariant.caption,
                              color: c.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < orders.length; i++) ...[
                    if (i > 0) const SizedBox(height: Space.sm),
                    _OrderCard(
                      visitId: visitId,
                      order: orders[i],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _OrderCard extends ConsumerStatefulWidget {
  const _OrderCard({
    required this.visitId,
    required this.order,
  });
  final String visitId;
  final MedicalOrder order;

  @override
  ConsumerState<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends ConsumerState<_OrderCard> {
  bool _downloading = false;

  Future<void> _downloadPdf() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final bytes = await ref
          .read(caregiverApiProvider)
          .medicalOrderPdf(widget.visitId, widget.order.id);
      if (!mounted) return;
      await saveAndSharePdfBytes(
        context,
        bytes,
        fileName: 'caresaath-prescription-${widget.order.id.substring(0, 8)}.pdf',
      );
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final order = widget.order;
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
                      child: Icon(
                        LucideIcons.pill,
                        size: 15,
                        color: c.brand(600),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppText(
                            m.name,
                            weight: AppFontWeight.semibold,
                            maxLines: 2,
                          ),
                          if (_medSub(m).isNotEmpty)
                            AppText(
                              _medSub(m),
                              variant: TypeVariant.caption,
                              color: c.textMuted,
                              maxLines: 2,
                            ),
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
                      child: Icon(
                        LucideIcons.flaskConical,
                        size: 15,
                        color: c.feedback('info600'),
                      ),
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
          const SizedBox(height: Space.md),
          const Divider(height: 1),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: t('p4Caregiver.detail.downloadPdf'),
                  icon: LucideIcons.download,
                  variant: ButtonVariant.secondary,
                  block: true,
                  loading: _downloading,
                  onPressed: _downloading ? null : _downloadPdf,
                ),
              ),
            ],
          ),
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
  const _OrderLabel({
    required this.icon,
    required this.tint,
    required this.text,
  });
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
        AppText(
          text,
          variant: TypeVariant.caption,
          weight: AppFontWeight.bold,
          color: c.textMuted,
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
        Skeleton(height: 168, radius: 24),
        SizedBox(height: Space.xl),
        Skeleton(height: 96, radius: 20),
        SizedBox(height: Space.lg),
        Skeleton(height: 240, radius: 20),
      ],
    );
  }
}

/// The caregiver's safety toolkit for an active visit: an emergency SOS, a
/// safety-report, and a dispute — each opens a focused sheet.
class _SafetyActions extends ConsumerWidget {
  const _SafetyActions({
    required this.onSos,
    required this.onReport,
    required this.onDispute,
  });
  final VoidCallback onSos;
  final VoidCallback onReport;
  final VoidCallback onDispute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return Column(
      children: [
        _SafetyRow(
          icon: LucideIcons.siren,
          tint: c.feedback('danger600'),
          label: t('p4CgVisit.safety.sosAction'),
          danger: true,
          onTap: onSos,
        ),
        const SizedBox(height: Space.sm),
        _SafetyRow(
          icon: LucideIcons.flag,
          tint: c.accent(600),
          label: t('p4CgVisit.safety.reportAction'),
          onTap: onReport,
        ),
        const SizedBox(height: Space.sm),
        _SafetyRow(
          icon: LucideIcons.gavel,
          tint: c.feedback('info600'),
          label: t('p4CgVisit.safety.disputeAction'),
          onTap: onDispute,
        ),
      ],
    );
  }
}

class _SafetyRow extends StatelessWidget {
  const _SafetyRow({
    required this.icon,
    required this.tint,
    required this.label,
    required this.onTap,
    this.danger = false,
  });
  final IconData icon;
  final Color tint;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: onTap,
      child: Row(
        children: [
          _IconChip(icon: icon, tint: tint),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(
              label,
              weight: AppFontWeight.bold,
              color: danger ? c.feedback('danger700') : c.text,
              maxLines: 1,
            ),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: c.textMuted),
        ],
      ),
    );
  }
}

/// A grabber + title header shared by the caregiver safety sheets.
class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: c.borderStrong,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(icon, color: iconFg, size: 24),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    title,
                    variant: TypeVariant.title,
                    weight: AppFontWeight.bold,
                  ),
                  const SizedBox(height: 2),
                  AppText(
                    subtitle,
                    variant: TypeVariant.small,
                    color: c.textMuted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Lets the caregiver pick how to confirm arrival: the family's OTP or a GPS
/// doorstep fix. Returns the chosen [CheckMethod] (or null if dismissed).
class _CheckInChooserSheet extends ConsumerWidget {
  const _CheckInChooserSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.md,
          Space.lg,
          Space.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SheetHeader(
              icon: LucideIcons.logIn,
              iconBg: c.brand(50),
              iconFg: c.brand(700),
              title: t('p4CgVisit.checkIn.chooseTitle'),
              subtitle: t('p4CgVisit.checkIn.chooseSubtitle'),
            ),
            const SizedBox(height: Space.lg),
            _SafetyRow(
              icon: LucideIcons.messageSquare,
              tint: c.brand(600),
              label: t('p4CgVisit.checkIn.otpTitle'),
              onTap: () => Navigator.of(context).pop(CheckMethod.otp),
            ),
            const SizedBox(height: Space.sm),
            _SafetyRow(
              icon: LucideIcons.locateFixed,
              tint: c.accent(600),
              label: t('p4CgVisit.checkIn.gpsTitle'),
              onTap: () => Navigator.of(context).pop(CheckMethod.gps),
            ),
          ],
        ),
      ),
    );
  }
}

/// Emergency SOS sheet: an optional note, public emergency numbers, a confirm
/// dialog, then POST /sos with the caregiver's live GPS. Mirrors the customer
/// SOS flow. No personal family/doctor contacts are ever shown.
class _SosSheet extends ConsumerStatefulWidget {
  const _SosSheet({required this.visitId});
  final String visitId;

  @override
  ConsumerState<_SosSheet> createState() => _SosSheetState();
}

class _SosSheetState extends ConsumerState<_SosSheet> {
  final _note = TextEditingController();
  bool _sending = false;
  bool _sent = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = ref.read(translateProvider);
    final confirmed = await showAppSheet<bool>(
      context: context,
      title: t('p4CgVisit.sos.confirmTitle'),
      subtitle: t('p4CgVisit.sos.confirmBody'),
      body: (_) => const SizedBox.shrink(),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: AppButton(
              label: t('p4CgVisit.sos.cancel'),
              variant: ButtonVariant.secondary,
              onPressed: () => Navigator.of(sheetCtx).pop(false),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppButton(
              label: t('p4CgVisit.sos.send'),
              variant: ButtonVariant.danger,
              onPressed: () => Navigator.of(sheetCtx).pop(true),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _sending = true);
    // Attach a live fix when we can get one quickly; the SOS fires regardless.
    final loc = await ref.read(locationServiceProvider).current();
    final note = _note.text.trim();
    try {
      await ref
          .read(caregiverApiProvider)
          .sos(
            SosInput(
              visitId: widget.visitId,
              note: note.isEmpty ? null : note,
              latitude: loc?.lat.toString(),
              longitude: loc?.lng.toString(),
            ),
          );
      if (!mounted) return;
      setState(() {
        _sending = false;
        // The backend may report notified contacts; the mobile UI intentionally
        // never renders personal contacts, only public emergency services.
        _sent = true;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.show(context, e.message, error: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.show(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final insets = MediaQuery.of(context).viewInsets.bottom;
    final sent = _sent;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            Space.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sent)
                _SosSuccess(t: t)
              else ...[
                _SheetHeader(
                  icon: LucideIcons.siren,
                  iconBg: c.dangerSoft,
                  iconFg: c.feedback('danger700'),
                  title: t('p4CgVisit.sos.title'),
                  subtitle: t('p4CgVisit.sos.subtitle'),
                ),
                const SizedBox(height: Space.lg),
                AppButton(
                  label: t('p4CgVisit.sos.send'),
                  icon: LucideIcons.siren,
                  variant: ButtonVariant.danger,
                  block: true,
                  loading: _sending,
                  onPressed: _sending ? null : _send,
                ),
                const SizedBox(height: Space.xs),
                AppText(
                  t('p4CgVisit.sos.onlyEmergency'),
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                  align: TextAlign.center,
                ),
                const SizedBox(height: Space.md),
                EmergencyServicesList(t: t),
                const SizedBox(height: Space.md),
                AppTextField(
                  label: t('p4CgVisit.sos.noteLabel'),
                  hint: t('p4CgVisit.sos.noteHint'),
                  controller: _note,
                  keyboardType: TextInputType.text,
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
  const _SosSuccess({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.feedback('success50'),
            shape: BoxShape.circle,
          ),
          child: Icon(
            LucideIcons.shieldCheck,
            color: c.feedback('success700'),
            size: 28,
          ),
        ),
        const SizedBox(height: Space.md),
        AppText(
          t('p4CgVisit.sos.successTitle'),
          variant: TypeVariant.title,
          weight: AppFontWeight.bold,
          align: TextAlign.center,
        ),
        const SizedBox(height: Space.xs),
        AppText(
          t('common.emergency.alerted'),
          color: c.textMuted,
          align: TextAlign.center,
        ),
        const SizedBox(height: Space.lg),
        EmergencyServicesList(t: t),
        const SizedBox(height: Space.lg),
        AppButton(
          label: t('p4CgVisit.sos.done'),
          block: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// Report-a-concern sheet: a priority and a description posted as a visit safety
/// report (distinct from the emergency SOS).
class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.visitId});
  final String visitId;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _desc = TextEditingController();
  IncidentPriority _priority = IncidentPriority.medium;
  bool _sending = false;
  bool _submitted = false;

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = ref.read(translateProvider);
    setState(() => _submitted = true);
    if (_desc.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(caregiverApiProvider)
          .reportSafety(
            visitId: widget.visitId,
            description: _desc.text.trim(),
            priority: _priority,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      AppToast.show(context, t('p4CgVisit.report.sent'));
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.show(context, e.message, error: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.show(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final insets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            Space.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SheetHeader(
                icon: LucideIcons.flag,
                iconBg: c.accent(600).withValues(alpha: c.isDark ? 0.24 : 0.14),
                iconFg: c.accent(700),
                title: t('p4CgVisit.report.title'),
                subtitle: t('p4CgVisit.report.subtitle'),
              ),
              const SizedBox(height: Space.lg),
              AppText(
                t('p4CgVisit.report.priority'),
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: c.textMuted,
              ),
              const SizedBox(height: Space.sm),
              Segmented<IncidentPriority>(
                value: _priority,
                onChanged: (v) => setState(() => _priority = v),
                options: [
                  SegmentOption(
                    IncidentPriority.low,
                    t('p4CgVisit.report.low'),
                  ),
                  SegmentOption(
                    IncidentPriority.medium,
                    t('p4CgVisit.report.medium'),
                  ),
                  SegmentOption(
                    IncidentPriority.high,
                    t('p4CgVisit.report.high'),
                  ),
                  SegmentOption(
                    IncidentPriority.critical,
                    t('p4CgVisit.report.critical'),
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              AppTextField(
                label: t('p4CgVisit.report.description'),
                hint: t('p4CgVisit.report.descriptionHint'),
                controller: _desc,
                keyboardType: TextInputType.multiline,
                errorText: _submitted && _desc.text.trim().isEmpty
                    ? t('p4CgVisit.report.required')
                    : null,
                onChanged: (_) {
                  if (_submitted) setState(() {});
                },
              ),
              const SizedBox(height: Space.xl),
              AppButton(
                label: t('p4CgVisit.report.send'),
                icon: LucideIcons.flag,
                block: true,
                loading: _sending,
                onPressed: _sending ? null : _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Raise-a-dispute sheet: a description posted to POST /disputes for admin review.
class _DisputeSheet extends ConsumerStatefulWidget {
  const _DisputeSheet({required this.visitId});
  final String visitId;

  @override
  ConsumerState<_DisputeSheet> createState() => _DisputeSheetState();
}

class _DisputeSheetState extends ConsumerState<_DisputeSheet> {
  final _desc = TextEditingController();
  bool _sending = false;
  bool _submitted = false;

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = ref.read(translateProvider);
    setState(() => _submitted = true);
    if (_desc.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(caregiverApiProvider)
          .raiseDispute(
            visitId: widget.visitId,
            description: _desc.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      AppToast.show(context, t('p4CgVisit.dispute.sent'));
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.show(context, e.message, error: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      AppToast.show(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final insets = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.md,
            Space.lg,
            Space.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SheetHeader(
                icon: LucideIcons.gavel,
                iconBg: c
                    .feedback('info600')
                    .withValues(alpha: c.isDark ? 0.24 : 0.14),
                iconFg: c.feedback('info600'),
                title: t('p4CgVisit.dispute.title'),
                subtitle: t('p4CgVisit.dispute.subtitle'),
              ),
              const SizedBox(height: Space.lg),
              AppTextField(
                label: t('p4CgVisit.dispute.description'),
                hint: t('p4CgVisit.dispute.descriptionHint'),
                controller: _desc,
                keyboardType: TextInputType.multiline,
                errorText: _submitted && _desc.text.trim().isEmpty
                    ? t('p4CgVisit.dispute.required')
                    : null,
                onChanged: (_) {
                  if (_submitted) setState(() {});
                },
              ),
              const SizedBox(height: Space.xl),
              AppButton(
                label: t('p4CgVisit.dispute.send'),
                icon: LucideIcons.gavel,
                block: true,
                loading: _sending,
                onPressed: _sending ? null : _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grouped thousands with a currency prefix (amounts arrive in paisa).
String _money(int paisa) {
  final r = (paisa / 100).round();
  final s = r.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return 'Rs ${r < 0 ? '-' : ''}$b';
}

/// The visit-note composer, matching the web flow: key-point chips that seed
/// the text, a roomy text area with a 4000-character budget, the
/// payment-must-be-verified warning, and a submit that stays disabled until
/// something has actually been written.
class _NoteSheet extends ConsumerStatefulWidget {
  const _NoteSheet({required this.paid});
  final bool paid;

  @override
  ConsumerState<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends ConsumerState<_NoteSheet> {
  static const _maxLen = 4000;
  static const _prompts = [
    'vitals',
    'medication',
    'care',
    'observations',
    'advice',
  ];
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Appends a prompt prefix on its own line, then parks the caret after it.
  void _append(String prefix) {
    final s = _controller.text;
    final next = s.isEmpty
        ? '$prefix '
        : (s.endsWith('\n') ? '$s$prefix ' : '$s\n$prefix ');
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final len = _controller.text.characters.length;
    final canSubmit = _controller.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.lg,
          Space.lg + MediaQuery.paddingOf(context).bottom,
        ),
        child: SingleChildScrollView(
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
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                ),
              ),
              const SizedBox(height: Space.lg),
              AppText(
                t('p4CgVisit.note.title'),
                variant: TypeVariant.lead,
                weight: AppFontWeight.extrabold,
              ),
              const SizedBox(height: 4),
              AppText(
                t('p4CgVisit.note.desc'),
                variant: TypeVariant.small,
                color: c.textMuted,
              ),
              if (!widget.paid) ...[
                const SizedBox(height: Space.md),
                Container(
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: c.accent(50),
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        LucideIcons.triangleAlert,
                        size: 16,
                        color: c.accent(700),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: AppText(
                          t('p4CgVisit.note.paymentRequired'),
                          variant: TypeVariant.small,
                          weight: AppFontWeight.semibold,
                          color: c.accent(700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final k in _prompts)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          _append(t('p4CgVisit.note.prompts.$k.prefix')),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: c.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.plus,
                              size: 13,
                              color: c.brand(700),
                            ),
                            const SizedBox(width: 4),
                            AppText(
                              t('p4CgVisit.note.prompts.$k.label'),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: c.brand(700),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Space.md),
              TextField(
                controller: _controller,
                minLines: 6,
                maxLines: 10,
                maxLength: _maxLen,
                autofocus: true,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(
                  fontFamily: kFontFamily,
                  fontSize: 15,
                  color: c.text,
                ),
                decoration: InputDecoration(
                  hintText: t('p4CgVisit.note.placeholder'),
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: Space.sm),
              AppText(
                t('p4CgVisit.note.counter', {'n': len}),
                variant: TypeVariant.caption,
                color: len >= _maxLen ? c.feedback('danger600') : c.textMuted,
                numeric: true,
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: t('p4Caregiver.detail.cancel'),
                      variant: ButtonVariant.secondary,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: AppButton(
                      label: 'Submit',
                      variant: ButtonVariant.primary,
                      onPressed: canSubmit
                          ? () =>
                                Navigator.of(context)
                                    .pop(_controller.text.trim())
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cash handover, mirroring the web rules exactly:
/// * only shown once the caregiver is at the home (checked in or later) and a
///   CASH payment exists that is still PENDING or already PAID;
/// * PAID  -> confirmation line plus the receipt download;
/// * caregiver already confirmed -> waiting on the family;
/// * otherwise -> the confirm action behind an explicit, irreversible prompt.
class _CashCard extends ConsumerStatefulWidget {
  const _CashCard({
    required this.visitId,
    required this.status,
    required this.payments,
  });
  final String visitId;
  final VisitStatus status;
  final List<VisitPaymentSummary> payments;

  @override
  ConsumerState<_CashCard> createState() => _CashCardState();
}

class _CashCardState extends ConsumerState<_CashCard> {
  static const _allowed = {
    VisitStatus.checkedIn,
    VisitStatus.inProgress,
    VisitStatus.checkedOut,
    VisitStatus.completed,
  };
  bool _busy = false;

  VisitPaymentSummary? get _payment {
    for (final p in widget.payments) {
      if (p.method == PaymentMethod.cash &&
          (p.status == PaymentStatus.pending ||
              p.status == PaymentStatus.paid)) {
        return p;
      }
    }
    return null;
  }

  Future<void> _confirm(VisitPaymentSummary payment) async {
    final t = ref.read(translateProvider);
    final ok = await showAppSheet<bool>(
      context: context,
      title: t('p4CgVisit.cash.confirmTitle'),
      subtitle: t('p4CgVisit.cash.confirmDescription', {
        'amount': _money(payment.amount),
      }),
      body: (_) => AppText(
        t('p4CgVisit.cash.confirmNote'),
        variant: TypeVariant.small,
        color: context.care.textMuted,
      ),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: AppButton(
              label: t('p4Caregiver.detail.cancel'),
              variant: ButtonVariant.secondary,
              onPressed: () => Navigator.of(sheetCtx).pop(false),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppButton(
              label: t('p4CgVisit.cash.confirmYes'),
              variant: ButtonVariant.primary,
              onPressed: () => Navigator.of(sheetCtx).pop(true),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(caregiverApiProvider).confirmCash(payment.id);
      if (!mounted) return;
      ref.invalidate(cgVisitDetailProvider(widget.visitId));
      AppToast.show(context, t('p4CgVisit.cash.confirmedToast'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final payment = _payment;
    if (payment == null || !_allowed.contains(widget.status)) {
      return const SizedBox.shrink();
    }
    final t = ref.watch(translateProvider);
    final c = context.care;

    return _Section(
      icon: LucideIcons.banknote,
      tint: c.brand(600),
      title: t('p4CgVisit.cash.title'),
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
                Expanded(
                  child: AppText(
                    t('p4CgVisit.cash.amountLabel'),
                    variant: TypeVariant.small,
                    color: c.textMuted,
                  ),
                ),
                AppText(
                  _money(payment.amount),
                  variant: TypeVariant.lead,
                  weight: AppFontWeight.extrabold,
                  numeric: true,
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            if (payment.status == PaymentStatus.paid) ...[
              _banner(
                c: c,
                bg: c.feedback('success50'),
                fg: c.feedback('success600'),
                icon: LucideIcons.circleCheck,
                text: payment.paidAt == null
                    ? t('p4CgVisit.cash.received')
                    : t('p4CgVisit.cash.receivedAt', {
                        'time': _fmtDateTime(payment.paidAt!),
                      }),
              ),
              const SizedBox(height: Space.md),
              AppButton(
                label: t('p4CgVisit.cash.receipt'),
                variant: ButtonVariant.secondary,
                block: true,
                onPressed: () => _receipt(payment),
              ),
            ] else if (payment.caregiverConfirmedAt != null)
              _banner(
                c: c,
                bg: c.accent(50),
                fg: c.accent(700),
                icon: LucideIcons.hourglass,
                text: t('p4CgVisit.cash.waitingCustomer'),
              )
            else ...[
              AppText(
                t('p4CgVisit.cash.pendingHint'),
                variant: TypeVariant.small,
                color: c.textMuted,
              ),
              const SizedBox(height: Space.md),
              AppButton(
                label: t('p4CgVisit.cash.confirm'),
                icon: LucideIcons.banknote,
                block: true,
                loading: _busy,
                onPressed: _busy ? null : () => _confirm(payment),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _receipt(VisitPaymentSummary payment) async {
    final t = ref.read(translateProvider);
    try {
      await ref.read(caregiverApiProvider).paymentReceipt(payment.id);
      if (!mounted) return;
      AppToast.show(context, t('p4CgVisit.cash.receipt'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    }
  }

  Widget _banner({
    required dynamic c,
    required Color bg,
    required Color fg,
    required IconData icon,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppText(
              text,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
