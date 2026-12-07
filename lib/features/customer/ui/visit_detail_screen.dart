import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/realtime/realtime_service.dart';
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
import '../../../shared/widgets/hosted_checkout_sheet.dart';
import '../../../shared/widgets/map_embed.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../../shared/widgets/pdf_share.dart';
import '../../calling/call_controller.dart';
import 'caregiver_profile_screen.dart' show caregiverProfileProvider;
import 'payments_screen.dart' show customerPaymentsProvider;
import '../data/customer_providers.dart';
import '../domain/customer_enums.dart';
import '../domain/medical_order.dart';
import '../domain/review.dart';
import '../domain/visit.dart';
import '../domain/visit_location.dart';

/// GET /customer/visits/:id, keyed by visit id.
final visitDetailProvider = FutureProvider.autoDispose
    .family<CustomerVisitDetail, String>((ref, id) {
      return ref.watch(customerApiProvider).getVisit(id);
    });

/// GET /customer/visits/:id/medical-orders, keyed by visit id.
final visitMedicalOrdersProvider = FutureProvider.autoDispose
    .family<List<MedicalOrder>, String>((ref, id) {
      return ref.watch(customerApiProvider).visitMedicalOrders(id);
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
/// Each entry is (wire status, p4Customer.visitDetail.tracker key suffix).
const List<(String, String)> _trackerSteps = [
  ('REQUESTED', 'requested'),
  ('CONFIRMED', 'confirmed'),
  ('EN_ROUTE', 'enRoute'),
  ('CHECKED_IN', 'checkedIn'),
  ('IN_PROGRESS', 'inProgress'),
  ('COMPLETED', 'completed'),
];

String _serviceLabel(Translate t, String s) => switch (s) {
  'NURSING' => t('p4Customer.visitDetail.service.nursing'),
  'PHYSIOTHERAPY' => t('p4Customer.visitDetail.service.physiotherapy'),
  'POST_SURGERY_CARE' => t('p4Customer.visitDetail.service.postSurgery'),
  'ELDERLY_CARE' => t('p4Customer.visitDetail.service.elderly'),
  'DOCTOR' => t('p4Customer.visitDetail.service.doctor'),
  _ => s,
};

String _specialtyLabel(Translate t, String s) => switch (s) {
  'NURSING' => t('p4Customer.visitDetail.role.nurse'),
  'PHYSIOTHERAPY' => t('p4Customer.visitDetail.role.physiotherapist'),
  'POST_SURGERY_CARE' => t('p4Customer.visitDetail.role.postSurgery'),
  'ELDERLY_CARE' => t('p4Customer.visitDetail.role.elderly'),
  'DOCTOR' => t('p4Customer.visitDetail.role.doctor'),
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
    final t = ref.read(translateProvider);
    final result = await showVisitStarPicker(context, t);
    if (result == null) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(customerApiProvider)
          .reviewVisit(
            widget.visitId,
            ReviewInput(
              rating: result.rating,
              comment: result.comment.isEmpty ? null : result.comment,
            ),
          );
      if (!mounted) return;
      ref.invalidate(visitDetailProvider(widget.visitId));
      AppToast.show(context, t('p4Customer.visitDetail.thanksReview'));
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _concern() => showVisitConcernSheet(context, widget.visitId);

  void _safety() => showVisitSafetySheet(context, widget.visitId);

  void _call() {
    // Audio call to the caregiver; the server resolves the callee from the
    // visit's other participant, so only the visitId is needed.
    ref
        .read(callControllerProvider.notifier)
        .startCall(
          widget.visitId,
          peerName: ref.read(translateProvider)(
            'p4Customer.visitDetail.caregiverPeer',
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(visitDetailProvider(widget.visitId));
    return AppScreen(
      title: t('p4Customer.visitDetail.title'),
      showBack: true,
      scroll: false,
      padding: EdgeInsets.zero,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (async.asData?.value != null &&
              async.asData!.value.booking.booking.status == 'CONFIRMED' &&
              async.asData!.value.visit.status != 'COMPLETED' &&
              async.asData!.value.visit.status != 'CANCELLED' &&
              async.asData!.value.visit.status != 'DECLINED')
            IconButton(
              tooltip: t('p4Customer.visitDetail.callCaregiver'),
              onPressed: _call,
              icon: Icon(LucideIcons.phone, color: context.care.primaryText),
            ),
          IconButton(
            tooltip: t('p4Customer.visitDetail.safetyTooltip'),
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
    final t = ref.watch(translateProvider);
    final v = detail.visit;
    final b = detail.booking.booking;
    final completed = v.status == 'COMPLETED';
    final cancelled = v.status == 'CANCELLED';
    final addr = detail.booking.address;
    final lat = double.tryParse(addr.latitude);
    final lng = double.tryParse(addr.longitude);
    final onTheWay = v.status == 'EN_ROUTE' || v.status == 'CHECKED_IN';
    // Name/rating for the header card come from the public caregiver profile.
    final publicCg = ref.watch(caregiverProfileProvider(b.caregiverId)).value;
    final cg = publicCg?.caregiver;

    return RefreshIndicator(
      color: context.care.brand(700),
      onRefresh: () async {
        ref.invalidate(visitDetailProvider(widget.visitId));
        ref.invalidate(visitMedicalOrdersProvider(widget.visitId));
        await ref
            .read(visitDetailProvider(widget.visitId).future)
            .catchError((_) => detail);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.lg,
          Space.lg,
          Space.xxl,
        ),
        children: [
          _HeaderCard(
            t: t,
            service: _serviceLabel(t, b.serviceType),
            date: _fmtDate(v.scheduledDate),
            time: formatTimeRange12(v.timeWindowStart, v.timeWindowEnd),
            status: v.status,
            // The visit endpoint carries no caregiver, so the public profile
            // supplies the name and rating; the card degrades to the service
            // label until it loads.
            caregiverName: cg?.user.fullName,
            caregiverPhotoUrl: publicCg?.caregiver.photoUrl,
            ratingAverage: cg == null
                ? null
                : double.tryParse(cg.ratingAverage),
            ratingCount: cg?.ratingCount,
            onCall: (b.status == 'CONFIRMED' &&
                    !completed &&
                    !cancelled &&
                    v.status != 'DECLINED')
                ? _call
                : null,
          ),
          const SizedBox(height: Space.xl),
          if (onTheWay &&
              lat != null &&
              lng != null &&
              lat != 0 &&
              lng != 0) ...[
            VisitOnTheWaySection(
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
              text: t('p4Customer.visitDetail.cancelledNotice'),
            )
          else
            _Section(
              title: t('p4Customer.visitDetail.statusTitle'),
              child: VisitStepTracker(
                t: t,
                visit: v,
                history: detail.statusHistory,
              ),
            ),
          const SizedBox(height: Space.lg),
          _Section(
            title: t('p4Customer.visitDetail.caregiver'),
            child: _Tile(
              icon: LucideIcons.shieldPlus,
              title: _specialtyLabel(t, b.serviceType),
              subtitle: t('p4Customer.visitDetail.yourCaregiver'),
            ),
          ),
          const SizedBox(height: Space.lg),
          _Section(
            title: t('p4Customer.visitDetail.patient'),
            child: _Tile(
              icon: LucideIcons.user,
              title: detail.booking.patient.name.isEmpty
                  ? t('p4Customer.visitDetail.patientFallback')
                  : detail.booking.patient.name,
              subtitle: detail.booking.address.city,
            ),
          ),
          if (!cancelled) ...[
            const SizedBox(height: Space.lg),
            _Section(
              title: t('p4Pay.pay.title'),
              child: VisitPaymentPanel(visitId: widget.visitId, detail: detail),
            ),
          ],
          if (detail.note != null) ...[
            const SizedBox(height: Space.lg),
            _Section(
              title: t('p4Customer.visitDetail.visitNotes'),
              child: VisitNoteCard(
                summary: detail.note!.summary,
                submittedAt: detail.note!.submittedAt,
              ),
            ),
          ],
          const SizedBox(height: Space.lg),
          VisitMedicalOrders(
            t: t,
            visitId: widget.visitId,
            doctorName: cg?.user.fullName ?? '',
            doctorLicense: publicCg?.licenseNumber ?? '',
            patientName: detail.booking.patient.name,
          ),
          if (completed) ...[
            const SizedBox(height: Space.lg),
            _Section(
              title: t('p4Customer.visitDetail.yourReview'),
              child: detail.review != null
                  ? VisitReviewCard(review: detail.review!)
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
                          loading: _submitting,
                          onPressed: _submitting ? null : _rate,
                        ),
                      ],
                    ),
            ),
          ],
          if (!cancelled) ...[
            const SizedBox(height: Space.xl),
            AppButton(
              label: t('p4Pay.concern.report'),
              variant: ButtonVariant.secondary,
              icon: LucideIcons.flag,
              block: true,
              onPressed: _concern,
            ),
          ],
          SizedBox(height: MediaQuery.of(context).padding.bottom),
        ],
      ),
    );
  }
}

/// Opens the Report a Concern bottom sheet for [visitId].
void showVisitConcernSheet(BuildContext context, String visitId) {
  final c = context.care;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
    ),
    builder: (_) => _ConcernSheet(visitId: visitId),
  );
}

/// Opens the Safety & SOS bottom sheet for [visitId].
void showVisitSafetySheet(BuildContext context, String visitId) {
  final c = context.care;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
    ),
    builder: (_) => _SafetySheet(visitId: visitId),
  );
}

/// The live "on the way" panel: a map that tracks the caregiver's position and,
/// while EN_ROUTE, a prominent ETA banner. Seeds the latest fix from
/// `GET /customer/visits/:id/location`, then live-updates from the
/// `visit.location` socket event scoped to this visit.
class VisitOnTheWaySection extends ConsumerStatefulWidget {
  const VisitOnTheWaySection({
    super.key,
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
  ConsumerState<VisitOnTheWaySection> createState() =>
      _VisitOnTheWaySectionState();
}

class _VisitOnTheWaySectionState extends ConsumerState<VisitOnTheWaySection> {
  VisitLocationFix? _fix;
  StreamSubscription<RealtimeEvent>? _sub;
  Timer? _poll;

  bool get _enRoute => widget.status == 'EN_ROUTE';

  @override
  void initState() {
    super.initState();
    _seed();
    _sub = ref.read(realtimeServiceProvider).events.listen(_onEvent);
    if (_enRoute) {
      _poll = Timer.periodic(const Duration(seconds: 10), (_) => _seed());
    }
  }

  /// One pull on open so the map/ETA show immediately (REST fallback), without
  /// clobbering any newer live fix that may have arrived meanwhile.
  Future<void> _seed() async {
    try {
      final fix = await ref
          .read(customerApiProvider)
          .getVisitLocation(widget.visitId);
      if (!mounted || fix == null) return;
      final changed =
          _fix == null ||
          fix.at.isAfter(_fix!.at) ||
          fix.lat != _fix!.lat ||
          fix.lng != _fix!.lng ||
          fix.etaMinutes != _fix!.etaMinutes;
      if (changed) {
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
    _poll?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final fix = _fix;
    final hasFix = fix != null && fix.lat != 0 && fix.lng != 0;
    final isFallbackSameSpot =
        hasFix &&
        fix.estimate &&
        (fix.lat - widget.addrLat).abs() < 0.0001 &&
        (fix.lng - widget.addrLng).abs() < 0.0001;
    final hasRealRoute = hasFix && !isFallbackSameSpot;
    return _Section(
      title: t('p4Customer.visitDetail.onTheWay'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_enRoute) ...[
            _EtaBanner(
              t: t,
              eta: fix?.etaMinutes,
              estimate: fix?.estimate ?? false,
            ),
            const SizedBox(height: Space.md),
          ],
          if (hasRealRoute)
            MapEmbed(
              lat: fix.lat,
              lng: fix.lng,
              destLat: widget.addrLat,
              destLng: widget.addrLng,
              originLabel: t('p4Customer.visitDetail.mapOrigin'),
              destLabel: t('p4Customer.visitDetail.mapDestination'),
              height: 240,
              interactive: true,
              onExpand: () => _openFullMap(
                context,
                lat: fix.lat,
                lng: fix.lng,
                destLat: widget.addrLat,
                destLng: widget.addrLng,
              ),
            )
          else
            MapEmbed(
              lat: widget.addrLat,
              lng: widget.addrLng,
              height: 220,
              interactive: true,
              onExpand: () => _openFullMap(
                context,
                lat: widget.addrLat,
                lng: widget.addrLng,
              ),
            ),
        ],
      ),
    );
  }

  void _openFullMap(
    BuildContext context, {
    required double lat,
    required double lng,
    double? destLat,
    double? destLng,
  }) {
    final t = ref.read(translateProvider);
    final sheetMapHeight = (MediaQuery.of(context).size.height * 0.65).clamp(
      380.0,
      620.0,
    );
    showAppSheet<void>(
      context: context,
      title: t('p4Customer.visitDetail.onTheWay'),
      body: (_) => MapEmbed(
        lat: lat,
        lng: lng,
        destLat: destLat,
        destLng: destLng,
        originLabel: t('p4Customer.visitDetail.mapOrigin'),
        destLabel: t('p4Customer.visitDetail.mapDestination'),
        height: sheetMapHeight,
        interactive: true,
      ),
    );
  }
}

/// A prominent "Arrives in ~X min" banner. Falls back to a plain "On the way"
/// line when no ETA is available yet; phrases a fallback estimate as "about".
class _EtaBanner extends StatelessWidget {
  const _EtaBanner({
    required this.t,
    required this.eta,
    required this.estimate,
  });
  final Translate t;
  final int? eta;
  final bool estimate;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final String label;
    if (eta == null) {
      label = t('p4Customer.visitDetail.eta.onTheWay');
    } else if (eta! <= 0) {
      label = t('p4Customer.visitDetail.eta.arrivingNow');
    } else {
      final dur = formatEtaDuration(eta!);
      label = estimate
          ? t('p4Customer.visitDetail.eta.exact', {'n': dur})
          : t('p4Customer.visitDetail.eta.about', {'n': dur});
    }
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: Space.md,
      ),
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
                AppText(
                  label,
                  variant: TypeVariant.lead,
                  weight: AppFontWeight.bold,
                  color: c.accent(700),
                ),
                AppText(
                  eta == null
                      ? t('p4Customer.visitDetail.eta.headingToYou')
                      : t('p4Customer.visitDetail.eta.onTheWaySub'),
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

Future<({int rating, String comment})?> showVisitStarPicker(
  BuildContext context,
  Translate t,
) async {
  return showAppSheet<({int rating, String comment})>(
    context: context,
    title: t('p4Customer.visitDetail.ratePicker.title'),
    subtitle: t('p4Customer.visitDetail.ratePicker.hint'),
    body: (sheetCtx) => _StarPickerBody(
      t: t,
      onCancel: () => Navigator.of(sheetCtx).pop(),
      onSubmit: (rating, comment) =>
          Navigator.of(sheetCtx).pop((rating: rating, comment: comment)),
    ),
  );
}

class _StarPickerBody extends StatefulWidget {
  const _StarPickerBody({
    required this.t,
    required this.onCancel,
    required this.onSubmit,
  });

  final Translate t;
  final VoidCallback onCancel;
  final void Function(int rating, String comment) onSubmit;

  @override
  State<_StarPickerBody> createState() => _StarPickerBodyState();
}

class _StarPickerBodyState extends State<_StarPickerBody> {
  final _controller = TextEditingController();
  int _selectedRating = 5;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = widget.t;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++)
              GestureDetector(
                onTap: () => setState(() => _selectedRating = i),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(
                    i <= _selectedRating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: i <= _selectedRating
                        ? c.accent(500)
                        : c.borderStrong,
                    size: 42,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.lg),
        AppTextField(
          hint: t('p4Pay.review.commentHint'),
          controller: _controller,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: Space.lg),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: t('p4Customer.visitDetail.ratePicker.cancel'),
                variant: ButtonVariant.secondary,
                onPressed: widget.onCancel,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: t('p4Customer.visitDetail.ratePicker.submit'),
                icon: LucideIcons.check,
                onPressed: () {
                  FocusScope.of(context).unfocus();
                  widget.onSubmit(_selectedRating, _controller.text.trim());
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The payment panel: shows a settled payment, lets the customer confirm a
/// pending cash payment, or — when nothing is paid yet — choose Cash or Card and
/// start a payment (Card opens the hosted checkout URL). Mirrors the web
/// PaymentPanel.
class VisitPaymentPanel extends ConsumerStatefulWidget {
  const VisitPaymentPanel({
    super.key,
    required this.visitId,
    required this.detail,
  });
  final String visitId;
  final CustomerVisitDetail detail;

  @override
  ConsumerState<VisitPaymentPanel> createState() => _VisitPaymentPanelState();
}

class _VisitPaymentPanelState extends ConsumerState<VisitPaymentPanel>
    with WidgetsBindingObserver {
  PaymentMethod _method = PaymentMethod.jazzcash;
  final _jcMobile = TextEditingController();
  final _jcCnic = TextEditingController();
  bool _busy = false;
  String? _launchedPaymentId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _jcMobile.dispose();
    _jcCnic.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _launchedPaymentId != null) {
      final id = _launchedPaymentId!;
      _launchedPaymentId = null;
      _verifyStripe(id, silent: true);
    }
  }

  String _rupees(int paisa) {
    final r = paisa / 100;
    if (r == r.roundToDouble()) {
      final s = r.round().toString();
      final b = StringBuffer();
      for (var i = 0; i < s.length; i++) {
        if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
        b.write(s[i]);
      }
      return 'Rs $b';
    }
    return 'Rs ${r.toStringAsFixed(2)}';
  }

  VisitPaymentSummary? get _active {
    final list = widget.detail.payments ?? const [];
    for (final p in list) {
      if (p.status == 'PAID') return p;
    }
    for (final p in list) {
      if (p.status == 'PENDING') return p;
    }
    return list.isEmpty ? null : list.first;
  }

  int get _amount {
    final b = widget.detail.booking.booking;
    final due = b.rateSnapshot - b.discountAmount;
    return due < 0 ? 0 : due;
  }

  Future<void> _confirmCash(String id) async {
    final t = ref.read(translateProvider);
    setState(() => _busy = true);
    try {
      await ref.read(customerApiProvider).confirmCash(id);
      if (!mounted) return;
      ref.invalidate(visitDetailProvider(widget.visitId));
      ref.invalidate(customerPaymentsProvider);
      AppToast.show(context, t('p4Pay.pay.cashConfirmed'));
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyStripe(String id, {bool silent = false}) async {
    final t = ref.read(translateProvider);
    if (!silent) setState(() => _busy = true);
    try {
      final res = await ref.read(customerApiProvider).confirmStripe(id);
      if (!mounted) return;
      ref.invalidate(visitDetailProvider(widget.visitId));
      ref.invalidate(customerPaymentsProvider);
      if (res.payment.status == 'PAID') {
        AppToast.show(context, t('p4Pay.pay.paymentVerified'));
      } else if (!silent) {
        AppToast.show(
          context,
          res.payment.status == 'FAILED'
              ? t('p4Pay.pay.paymentCancelled')
              : t('p4Pay.pay.notPaidYet'),
          error: res.payment.status == 'PENDING',
        );
      }
    } on ApiError catch (e) {
      if (!mounted || silent) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted && !silent) setState(() => _busy = false);
    }
  }

  Future<void> _cancelGateway(String id) async {
    final t = ref.read(translateProvider);
    setState(() => _busy = true);
    try {
      await ref.read(customerApiProvider).cancelPayment(id);
      if (!mounted) return;
      _launchedPaymentId = null;
      ref.invalidate(visitDetailProvider(widget.visitId));
      ref.invalidate(customerPaymentsProvider);
      AppToast.show(context, t('p4Pay.pay.paymentCancelled'));
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pay() async {
    final t = ref.read(translateProvider);
    final mobileDigits = _jcMobile.text.replaceAll(RegExp(r'\D'), '');
    final cnicDigits = _jcCnic.text.replaceAll(RegExp(r'\D'), '');
    if (_method == PaymentMethod.jazzcash &&
        (mobileDigits.length < 10 || cnicDigits.length != 6)) {
      AppToast.show(
        context,
        'Enter your JazzCash mobile number (03XXXXXXXXX) and last 6 digits of CNIC.',
        error: true,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await ref.read(customerApiProvider).initiatePayment(
            visitId: widget.visitId,
            method: _method,
            mobileNumber:
                _method == PaymentMethod.jazzcash ? mobileDigits : null,
            cnicLast6: _method == PaymentMethod.jazzcash ? cnicDigits : null,
          );
      if (!mounted) return;
      if (res.checkoutForm != null) {
        final paid = await HostedCheckoutSheet.open(
          context,
          actionUrl: res.checkoutForm!.actionUrl,
          fields: res.checkoutForm!.fields,
          title: 'JazzCash Card Checkout',
        );
        if (mounted && paid == true) {
          AppToast.show(context, t('p4Pay.pay.paymentVerified'));
        } else if (mounted && paid == false) {
          AppToast.show(context, t('p4Pay.pay.paymentCancelled'), error: true);
        }
      } else if (res.checkoutUrl != null) {
        _launchedPaymentId = res.payment.id;
        final uri = Uri.parse(res.checkoutUrl!);
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (mounted) AppToast.show(context, t('p4Pay.pay.checkoutOpened'));
      } else if (res.payment.status == 'PAID') {
        AppToast.show(context, t('p4Pay.pay.paymentVerified'));
      } else if (res.pendingMessage != null) {
        AppToast.show(context, res.pendingMessage!);
      } else {
        AppToast.show(context, t('p4Pay.pay.cashStarted'));
      }
      ref.invalidate(visitDetailProvider(widget.visitId));
      ref.invalidate(customerPaymentsProvider);
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final p = _active;

    if (p != null && p.status == 'PAID') {
      return Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.feedback('success50'),
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: c.feedback('success200')),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.feedback('success600'),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                LucideIcons.check,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    t('p4Pay.pay.paid'),
                    variant: TypeVariant.body,
                    weight: AppFontWeight.extrabold,
                    color: c.feedback('success700'),
                  ),
                  const SizedBox(height: 2),
                  AppText(
                    '${_rupees(p.amount)} · ${_methodName(t, p.method)}',
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.semibold,
                    color: c.feedback('success700'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (p != null && p.status == 'PENDING') {
      final awaitingCaregiver = p.customerConfirmedAt != null;
      const cashConfirmStatuses = {
        'CHECKED_IN',
        'IN_PROGRESS',
        'CHECKED_OUT',
        'COMPLETED',
      };
      final visitArrived =
          cashConfirmStatuses.contains(widget.detail.visit.status);
      final canCancelUnconfirmedCash =
          p.customerConfirmedAt == null && p.caregiverConfirmedAt == null;
      if (p.method == 'CASH') {
        return _wrap(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _amountRow(c, t, p.amount),
              const SizedBox(height: Space.md),
              if (awaitingCaregiver)
                _note(c, t('p4Pay.pay.awaitingCaregiver'))
              else if (visitArrived)
                AppButton(
                  label: t('p4Pay.pay.confirmCash'),
                  variant: ButtonVariant.success,
                  icon: LucideIcons.circleCheck,
                  block: true,
                  loading: _busy,
                  onPressed: _busy ? null : () => _confirmCash(p.id),
                )
              else
                _note(c, t('p4Pay.pay.waitArrivalToConfirmCash')),
              if (canCancelUnconfirmedCash) ...[
                const SizedBox(height: Space.sm),
                AppButton(
                  label: t('p4Pay.pay.cancelPayment'),
                  variant: ButtonVariant.dangerOutline,
                  icon: LucideIcons.x,
                  block: true,
                  onPressed: _busy ? null : () => _cancelGateway(p.id),
                ),
              ],
            ],
          ),
        );
      }
      return _wrap(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _amountRow(c, t, p.amount),
            const SizedBox(height: Space.md),
            _note(c, t('p4Pay.pay.cardProcessing')),
            const SizedBox(height: Space.md),
            AppButton(
              label: t('p4Pay.pay.verifyPayment'),
              icon: LucideIcons.circleCheck,
              block: true,
              loading: _busy,
              onPressed: _busy ? null : () => _verifyStripe(p.id),
            ),
            const SizedBox(height: Space.sm),
            AppButton(
              label: t('p4Pay.pay.cancelPayment'),
              variant: ButtonVariant.dangerOutline,
              icon: LucideIcons.x,
              block: true,
              onPressed: _busy ? null : () => _cancelGateway(p.id),
            ),
          ],
        ),
      );
    }

    // No payment yet — clean 3-card selector (JazzCash / Bank Card / Cash).
    return _wrap(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _amountRow(c, t, _amount),
          const SizedBox(height: Space.md),
          Divider(height: 1, color: c.border),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: _PayMethodCard(
                  icon: LucideIcons.smartphone,
                  label: t('p4Pay.pay.jazzcash'),
                  selected: _method == PaymentMethod.jazzcash,
                  onTap: () => setState(() => _method = PaymentMethod.jazzcash),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _PayMethodCard(
                  icon: LucideIcons.creditCard,
                  label: 'Bank card',
                  selected: _method == PaymentMethod.card,
                  onTap: () => setState(() => _method = PaymentMethod.card),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _PayMethodCard(
                  icon: LucideIcons.banknote,
                  label: t('p4Pay.pay.cash'),
                  selected: _method == PaymentMethod.cash,
                  onTap: () => setState(() => _method = PaymentMethod.cash),
                ),
              ),
            ],
          ),
          if (_method == PaymentMethod.jazzcash) ...[
            const SizedBox(height: Space.md),
            AppTextField(
              label: 'JazzCash mobile number',
              hint: '03123456789',
              controller: _jcMobile,
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: Space.sm),
            AppTextField(
              label: 'CNIC (last 6 digits)',
              hint: '345678',
              controller: _jcCnic,
              keyboardType: TextInputType.number,
            ),
          ],
          const SizedBox(height: Space.md),
          AppButton(
            label: _method == PaymentMethod.cash
                ? t('p4Pay.pay.payCash')
                : _method == PaymentMethod.jazzcash
                    ? 'Pay ${_rupees(_amount)} via JazzCash'
                    : 'Pay ${_rupees(_amount)} by Bank Card',
            icon: _method == PaymentMethod.cash
                ? LucideIcons.banknote
                : _method == PaymentMethod.jazzcash
                    ? LucideIcons.smartphone
                    : LucideIcons.creditCard,
            block: true,
            loading: _busy,
            onPressed: _busy ? null : _pay,
          ),
        ],
      ),
    );
  }

  Widget _amountRow(dynamic c, Translate t, int amount) => Row(
    children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: c.brand(50),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        alignment: Alignment.center,
        child: Icon(LucideIcons.wallet, size: 17, color: c.brand(700)),
      ),
      const SizedBox(width: Space.md),
      Expanded(
        child: AppText(
          t('p4Pay.pay.amountDue'),
          variant: TypeVariant.small,
          weight: AppFontWeight.semibold,
          color: c.textMuted,
        ),
      ),
      AppText(
        _rupees(amount),
        variant: TypeVariant.lead,
        weight: AppFontWeight.extrabold,
        color: c.brand(700),
        numeric: true,
      ),
    ],
  );

  Widget _note(dynamic c, String text) => Container(
    padding: const EdgeInsets.all(Space.md),
    decoration: BoxDecoration(
      color: c.accent(50),
      borderRadius: BorderRadius.circular(Radii.lg),
      border: Border.all(color: c.accent(200)),
    ),
    child: Row(
      children: [
        Icon(LucideIcons.info, size: 18, color: c.accent(700)),
        const SizedBox(width: Space.sm),
        Expanded(
          child: AppText(
            text,
            variant: TypeVariant.small,
            color: c.accent(700),
          ),
        ),
      ],
    ),
  );

  Widget _wrap({required Widget child}) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black.withValues(alpha: 0.28)
                : c.cardShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _PayMethodCard extends StatelessWidget {
  const _PayMethodCard({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? c.brand(50) : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(
            color: selected ? c.brand(700) : c.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: selected ? c.brand(700) : c.textMuted),
            const SizedBox(width: 7),
            AppText(
              label,
              variant: TypeVariant.small,
              weight: selected
                  ? AppFontWeight.extrabold
                  : AppFontWeight.semibold,
              color: selected ? c.brand(800) : c.text,
            ),
          ],
        ),
      ),
    );
  }
}

String _methodName(Translate t, String m) => switch (m) {
  'CASH' => t('p4Pay.pay.cash'),
  'CARD' => t('p4Pay.pay.card'),
  'JAZZCASH' => 'JazzCash',
  'EASYPAISA' => 'Easypaisa',
  _ => m,
};

/// Report-a-concern sheet: a priority and a description posted as a visit safety
/// report (distinct from the emergency SOS).
class _ConcernSheet extends ConsumerStatefulWidget {
  const _ConcernSheet({required this.visitId});
  final String visitId;

  @override
  ConsumerState<_ConcernSheet> createState() => _ConcernSheetState();
}

class _ConcernSheetState extends ConsumerState<_ConcernSheet> {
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
          .read(customerApiProvider)
          .reportVisitSafety(
            widget.visitId,
            description: _desc.text.trim(),
            priority: _priority,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      AppToast.show(context, t('p4Pay.concern.sent'));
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
              AppText(
                t('p4Pay.concern.title'),
                variant: TypeVariant.title,
                weight: AppFontWeight.bold,
              ),
              const SizedBox(height: Space.xs),
              AppText(
                t('p4Pay.concern.subtitle'),
                variant: TypeVariant.small,
                color: c.textMuted,
              ),
              const SizedBox(height: Space.lg),
              AppText(
                t('p4Pay.concern.priority'),
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: c.textMuted,
              ),
              const SizedBox(height: Space.sm),
              Segmented<IncidentPriority>(
                value: _priority,
                onChanged: (v) => setState(() => _priority = v),
                options: [
                  SegmentOption(IncidentPriority.low, t('p4Pay.concern.low')),
                  SegmentOption(
                    IncidentPriority.medium,
                    t('p4Pay.concern.medium'),
                  ),
                  SegmentOption(IncidentPriority.high, t('p4Pay.concern.high')),
                  SegmentOption(
                    IncidentPriority.critical,
                    t('p4Pay.concern.critical'),
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              AppTextField(
                label: t('p4Pay.concern.description'),
                hint: t('p4Pay.concern.descriptionHint'),
                controller: _desc,
                keyboardType: TextInputType.multiline,
                errorText: _submitted && _desc.text.trim().isEmpty
                    ? t('p4Pay.concern.required')
                    : null,
                onChanged: (_) {
                  if (_submitted) setState(() {});
                },
              ),
              const SizedBox(height: Space.xl),
              AppButton(
                label: t('p4Pay.concern.send'),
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

/// The Safety & SOS sheet: an optional note, public emergency numbers, and a
/// prominent red Send SOS action that confirms, calls POST /sos, then shows the
/// same public numbers. No personal family/doctor contacts are ever shown.
class _SafetySheet extends ConsumerStatefulWidget {
  const _SafetySheet({required this.visitId});
  final String visitId;

  @override
  ConsumerState<_SafetySheet> createState() => _SafetySheetState();
}

class _SafetySheetState extends ConsumerState<_SafetySheet> {
  final _note = TextEditingController();
  bool _sending = false;
  bool _sent = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final c = context.care;
    final t = ref.read(translateProvider);
    final confirmed = await showAppSheet<bool>(
      context: context,
      title: t('p4Customer.visitDetail.sos.confirmTitle'),
      subtitle: t('p4Customer.visitDetail.sos.confirmBody'),
      body: (_) => const SizedBox(height: Space.sm),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(sheetCtx).pop(false),
              child: AppText(
                t('p4Customer.visitDetail.sos.cancel'),
                weight: AppFontWeight.semibold,
                color: c.textMuted,
              ),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.of(sheetCtx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: c.feedback('danger600'),
              ),
              child: AppText(
                t('p4Customer.visitDetail.sos.send'),
                weight: AppFontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _sending = true);
    final note = _note.text.trim();
    try {
      await ref
          .read(customerApiProvider)
          .sos(visitId: widget.visitId, note: note.isEmpty ? null : note);
      if (!mounted) return;
      setState(() {
        _sending = false;
        // The backend may still report notifiedAdmins/Contacts; the mobile UI
        // intentionally never renders personal contacts, only public services.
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
              if (sent)
                _SosSuccess(t: t)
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
                      child: Icon(
                        LucideIcons.siren,
                        color: c.feedback('danger700'),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppText(
                            t('p4Customer.visitDetail.sos.title'),
                            variant: TypeVariant.title,
                            weight: AppFontWeight.bold,
                          ),
                          const SizedBox(height: 2),
                          AppText(
                            t('p4Customer.visitDetail.sos.subtitle'),
                            variant: TypeVariant.small,
                            color: c.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.lg),
                AppButton(
                  label: t('p4Customer.visitDetail.sos.send'),
                  icon: LucideIcons.siren,
                  variant: ButtonVariant.danger,
                  block: true,
                  loading: _sending,
                  onPressed: _sending ? null : _send,
                ),
                const SizedBox(height: Space.xs),
                AppText(
                  t('p4Customer.visitDetail.sos.onlyEmergency'),
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                  align: TextAlign.center,
                ),
                const SizedBox(height: Space.md),
                EmergencyServicesList(t: t),
                const SizedBox(height: Space.md),
                AppTextField(
                  label: t('p4Customer.visitDetail.sos.noteLabel'),
                  hint: t('p4Customer.visitDetail.sos.noteHint'),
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
          t('p4Customer.visitDetail.sos.successTitle'),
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
          label: t('p4Customer.visitDetail.sos.done'),
          block: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.t,
    required this.service,
    required this.date,
    required this.time,
    required this.status,
    this.caregiverName,
    this.caregiverPhotoUrl,
    this.ratingAverage,
    this.ratingCount,
    this.onCall,
  });
  final Translate t;
  final String service;
  final String date;
  final String time;
  final String status;
  final String? caregiverName;
  final String? caregiverPhotoUrl;
  final double? ratingAverage;
  final int? ratingCount;
  final VoidCallback? onCall;

  ({Color bg, Color fg, String label}) _chip(BuildContext ctx) {
    final c = ctx.care;
    switch (status) {
      // One palette everywhere: green = finished, teal = happening now,
      // muted = still ahead, red = ended badly.
      case 'COMPLETED':
      case 'CHECKED_OUT':
        return (
          bg: c.feedback('success50'),
          fg: c.feedback('success700'),
          label: t('p4Customer.visitDetail.status.completed'),
        );
      case 'IN_PROGRESS':
        return (
          bg: c.brand(50),
          fg: c.brand(700),
          label: t('p4Customer.visitDetail.status.inProgress'),
        );
      case 'CHECKED_IN':
        return (
          bg: c.brand(50),
          fg: c.brand(700),
          label: t('p4Customer.visitDetail.status.checkedIn'),
        );
      case 'EN_ROUTE':
        return (
          bg: c.accent(50),
          fg: c.accent(700),
          label: t('p4Customer.visitDetail.status.enRoute'),
        );
      case 'CONFIRMED':
        return (
          bg: c.surfaceMuted,
          fg: c.textMuted,
          label: t('p4Customer.visitDetail.status.confirmed'),
        );
      case 'CANCELLED':
      case 'DECLINED':
        return (
          bg: c.dangerSoft,
          fg: c.feedback('danger700'),
          label: t('p4Customer.visitDetail.status.cancelled'),
        );
      default:
        return (
          bg: c.surfaceMuted,
          fg: c.textMuted,
          label: t('p4Customer.visitDetail.status.requested'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final st = _chip(context);
    final name = (caregiverName ?? '').trim();
    final rating = ratingAverage;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black.withValues(alpha: 0.3)
                : c.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status on its own row so a long name keeps the full width.
          Row(
            children: [
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: st.bg,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: st.fg,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    AppText(
                      st.label,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: st.fg,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          // Who is coming — the thing a family actually looks for first.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  shape: BoxShape.circle,
                ),
                child: Avatar(
                  name: name.isEmpty ? service : name,
                  photoUrl: caregiverPhotoUrl,
                  size: 56,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(
                      name.isEmpty ? service : name,
                      variant: TypeVariant.title,
                      weight: AppFontWeight.extrabold,
                      maxLines: 2,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: AppText(
                            service,
                            variant: TypeVariant.small,
                            weight: AppFontWeight.semibold,
                            color: c.primaryText,
                            maxLines: 1,
                          ),
                        ),
                        if (rating != null && rating > 0) ...[
                          const SizedBox(width: Space.sm),
                          Icon(
                            LucideIcons.star,
                            size: 14,
                            color: c.accent(500),
                          ),
                          const SizedBox(width: 3),
                          AppText(
                            rating.toStringAsFixed(1),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            numeric: true,
                          ),
                          if (ratingCount != null && ratingCount! > 0) ...[
                            const SizedBox(width: 3),
                            AppText(
                              '($ratingCount)',
                              variant: TypeVariant.caption,
                              color: c.textMuted,
                              numeric: true,
                            ),
                          ],
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Divider(height: 1, thickness: 1, color: c.border),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Icon(LucideIcons.calendarDays, size: 15, color: c.textMuted),
              const SizedBox(width: 6),
              Flexible(
                child: AppText(
                  date,
                  variant: TypeVariant.small,
                  color: c.textMuted,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: Space.lg),
              Icon(LucideIcons.clock, size: 15, color: c.textMuted),
              const SizedBox(width: 6),
              Flexible(
                child: AppText(
                  time,
                  variant: TypeVariant.small,
                  color: c.textMuted,
                  numeric: true,
                  maxLines: 1,
                ),
              ),
            ],
          ),
          if (onCall != null) ...[
            const SizedBox(height: Space.md),
            AppButton(
              label: t('p4Customer.visitDetail.callCaregiver'),
              icon: LucideIcons.phone,
              variant: ButtonVariant.secondary,
              block: true,
              onPressed: onCall,
            ),
          ],
        ],
      ),
    );
  }
}

class VisitStepTracker extends StatelessWidget {
  const VisitStepTracker({
    super.key,
    required this.t,
    required this.visit,
    required this.history,
  });
  final Translate t;
  final Visit visit;
  final List<VisitStatusHistory> history;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final times = <String, String>{};
    if (visit.createdAt.isNotEmpty) {
      times['REQUESTED'] = visit.createdAt;
    }
    for (final h in history) {
      times[h.toStatus] = h.at;
    }
    // Map CHECKED_OUT to the IN_PROGRESS step so progress stays strictly
    // sequential and never leaves an earlier step (like Confirmed) unchecked.
    final normalizedStatus = visit.status == 'CHECKED_OUT'
        ? 'IN_PROGRESS'
        : visit.status;
    var currentIndex = _trackerSteps.indexWhere(
      (s) => s.$1 == normalizedStatus,
    );
    if (currentIndex < 0) {
      for (var i = _trackerSteps.length - 1; i >= 0; i--) {
        if (times.containsKey(_trackerSteps[i].$1)) {
          currentIndex = i;
          break;
        }
      }
    }
    final completedAll = visit.status == 'COMPLETED';

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black.withValues(alpha: 0.28)
                : c.cardShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < _trackerSteps.length; i++)
            _StepRow(
              label: t('p4Customer.visitDetail.tracker.${_trackerSteps[i].$2}'),
              at: times[_trackerSteps[i].$1],
              isFirst: i == 0,
              isLast: i == _trackerSteps.length - 1,
              done: completedAll || (currentIndex >= 0 && i < currentIndex),
              active: !completedAll && i == currentIndex,
              nextDone: completedAll || (currentIndex >= 0 && i < currentIndex),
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
    // green = finished, teal halo + inner dot = happening now, muted ring = ahead.
    final doneColor = c.feedback('success700');
    final activeColor = c.brand(700);
    final lineAbove = isFirst
        ? Colors.transparent
        : (done
              ? doneColor
              : active
              ? doneColor
              : c.border);
    final lineBelow = isLast
        ? Colors.transparent
        : (nextDone ? doneColor : c.border);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                Expanded(child: Container(width: 2, color: lineAbove)),
                if (done)
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: doneColor,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.check,
                      size: 12,
                      color: Colors.white,
                    ),
                  )
                else if (active)
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: c.brand(100),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: activeColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  )
                else
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.borderStrong, width: 2),
                    ),
                  ),
                Expanded(child: Container(width: 2, color: lineBelow)),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.sm),
              child: Row(
                children: [
                  Expanded(
                    child: AppText(
                      label,
                      weight: active || done
                          ? AppFontWeight.bold
                          : AppFontWeight.medium,
                      color: active
                          ? activeColor
                          : (done ? doneColor : c.textMuted),
                    ),
                  ),
                  if (at != null) ...[
                    const SizedBox(width: Space.sm),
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
          child: AppText(
            title,
            variant: TypeVariant.body,
            weight: AppFontWeight.extrabold,
            color: c.text,
          ),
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
      padding: const EdgeInsets.all(Space.md + 2),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black.withValues(alpha: 0.28)
                : c.cardShadow,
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
              borderRadius: BorderRadius.circular(Radii.md),
            ),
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
                  AppText(
                    subtitle!,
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

class VisitNoteCard extends ConsumerWidget {
  const VisitNoteCard({
    super.key,
    required this.summary,
    required this.submittedAt,
  });
  final String summary;
  final String submittedAt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black.withValues(alpha: 0.28)
                : c.cardShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                alignment: Alignment.center,
                child: Icon(
                  LucideIcons.clipboardList,
                  size: 16,
                  color: c.brand(700),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      t('p4Customer.visitDetail.noteTitle'),
                      variant: TypeVariant.small,
                      weight: AppFontWeight.extrabold,
                    ),
                    if (submittedAt.isNotEmpty)
                      AppText(
                        _fmtDateTime(submittedAt),
                        variant: TypeVariant.caption,
                        color: c.textMuted,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Divider(height: 1, color: c.border),
          const SizedBox(height: Space.md),
          AppText(summary, variant: TypeVariant.body, color: c.text),
        ],
      ),
    );
  }
}

class VisitReviewCard extends StatelessWidget {
  const VisitReviewCard({super.key, required this.review});
  final Review review;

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
            color: c.isDark
                ? Colors.black.withValues(alpha: 0.28)
                : c.cardShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                Icon(
                  i <= review.rating
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: i <= review.rating ? c.accent(500) : c.borderStrong,
                  size: 22,
                ),
              const SizedBox(width: Space.sm),
              AppText(
                '${review.rating}.0 / 5',
                variant: TypeVariant.small,
                weight: AppFontWeight.extrabold,
                color: c.text,
              ),
            ],
          ),
          if ((review.comment ?? '').isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            AppText(
              review.comment!,
              variant: TypeVariant.body,
              color: c.textMuted,
            ),
          ],
        ],
      ),
    );
  }
}

class VisitMedicalOrders extends ConsumerWidget {
  const VisitMedicalOrders({
    super.key,
    required this.t,
    required this.visitId,
    required this.doctorName,
    required this.doctorLicense,
    required this.patientName,
  });
  final Translate t;
  final String visitId;
  final String doctorName;
  final String doctorLicense;
  final String patientName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(visitMedicalOrdersProvider(visitId));
    return async.when(
      loading: () => _Section(
        title: t('p4Customer.visitDetail.orders.title'),
        child: const Skeleton(height: 72),
      ),
      // A visit with no orders (or an unauthorized/absent endpoint) simply
      // shows nothing rather than an error block.
      error: (_, _) => const SizedBox.shrink(),
      data: (orders) {
        if (orders.isEmpty) return const SizedBox.shrink();
        return _Section(
          title: t('p4Customer.visitDetail.orders.titleCount', {
            'n': orders.length,
          }),
          child: Column(
            children: [
              for (var i = 0; i < orders.length; i++) ...[
                if (i > 0) const SizedBox(height: Space.sm),
                _OrderCard(
                  t: t,
                  visitId: visitId,
                  order: orders[i],
                  doctorName: doctorName,
                  doctorLicense: doctorLicense,
                  patientName: patientName,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _OrderCard extends ConsumerStatefulWidget {
  const _OrderCard({
    required this.t,
    required this.visitId,
    required this.order,
    required this.doctorName,
    required this.doctorLicense,
    required this.patientName,
  });
  final Translate t;
  final String visitId;
  final MedicalOrder order;
  final String doctorName;
  final String doctorLicense;
  final String patientName;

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
          .read(customerApiProvider)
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
    final t = widget.t;
    final order = widget.order;
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md + 2),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black.withValues(alpha: 0.28)
                : c.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((order.diagnosis ?? '').isNotEmpty) ...[
            AppText(
              t('p4Customer.visitDetail.orders.diagnosis'),
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.textMuted,
            ),
            const SizedBox(height: 2),
            AppText(order.diagnosis!, weight: AppFontWeight.semibold),
          ],
          if (order.medicines.isNotEmpty) ...[
            if ((order.diagnosis ?? '').isNotEmpty)
              const SizedBox(height: Space.md),
            AppText(
              t('p4Customer.visitDetail.orders.medicines'),
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.textMuted,
            ),
            const SizedBox(height: Space.xs),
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
            AppText(
              t('p4Customer.visitDetail.orders.labTests'),
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.textMuted,
            ),
            const SizedBox(height: Space.xs),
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
                        color: c.accent(600),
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
          if (order.labTests.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            AppButton(
              label: t('p4Customer.visitDetail.orders.bookSampleCollection', {
                'n': order.labTests.length,
              }),
              icon: LucideIcons.truck,
              variant: ButtonVariant.secondary,
              onPressed: () {
                AppToast.show(
                  context,
                  t('p4Customer.visitDetail.orders.sampleCollectionQueued', {
                    'n': order.labTests.length,
                  }),
                );
              },
            ),
          ],
          const SizedBox(height: Space.md),
          const Divider(height: 1),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: t('p4Customer.visitDetail.downloadPdf'),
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

class VisitMutedCard extends StatelessWidget {
  const VisitMutedCard({super.key, required this.icon, required this.text});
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
