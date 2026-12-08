import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/care_request.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import '../domain/patient.dart';

String _formatPkr(int paisa) {
  final r = (paisa / 100).round();
  final s = r.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return 'PKR ${r < 0 ? '-' : ''}${buf.toString()}';
}

String _specialtyLabel(Translate t, Specialty? s) => switch (s) {
      Specialty.doctor => t('p4Customer.findCare.filters.doctor'),
      Specialty.nursing => t('p4Customer.findCare.filters.nursing'),
      Specialty.physiotherapy => t('p4Customer.findCare.filters.physiotherapy'),
      Specialty.postSurgeryCare => t('p4Customer.findCare.filters.postSurgery'),
      Specialty.elderlyCare => t('p4Customer.findCare.filters.elderly'),
      null => '',
    };

String _countdownMMSS(String isoExpiresAt) {
  final exp = DateTime.tryParse(isoExpiresAt)?.toUtc();
  if (exp == null) return '--:--';
  final diff = exp.difference(ServerClock.nowUtc());
  if (diff.isNegative) return '00:00';
  final mins = diff.inMinutes.clamp(0, 99);
  final secs = (diff.inSeconds % 60).clamp(0, 59);
  return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}

String _radiusLabel(Translate t, int meters) {
  if (meters >= 50000) return t('p4Customer.liveRadar.cityWideRadius');
  if (meters < 1000) return '${meters}m';
  final kmStr = meters % 1000 == 0
      ? '${meters ~/ 1000}'
      : (meters / 1000).toStringAsFixed(1);
  return t('p4Customer.liveRadar.kmRadius', {'km': kmStr});
}

/// Top warning banner when the customer has a live visit or unpaid balance.
class CustomerBookingGuardBanner extends ConsumerWidget {
  const CustomerBookingGuardBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final guard = ref.watch(customerBookingGuardProvider).value;
    if (guard == null || !guard.isHardBlocked) return const SizedBox.shrink();

    final targetRoute = guard.unpaidVisitId != null
        ? '/customer/visit/${guard.unpaidVisitId}'
        : guard.liveVisitId != null
            ? '/customer/visit/${guard.liveVisitId}'
            : guard.liveBookingId != null
                ? '/customer/booking/${guard.liveBookingId}'
                : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.feedback('danger50'),
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.feedback('danger200')),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              LucideIcons.triangleAlert,
              size: 18,
              color: c.feedback('danger600'),
            ),
            const SizedBox(width: Space.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(
                    guard.hasUnpaidPayment
                        ? t('p4Customer.liveRadar.unpaidBlockedTitle')
                        : t('p4Customer.liveRadar.liveBlockedTitle'),
                    weight: AppFontWeight.bold,
                    color: c.feedback('danger700'),
                  ),
                  const SizedBox(height: 2),
                  AppText(
                    guard.hasUnpaidPayment
                        ? t('p4Customer.liveRadar.unpaidBlockedBody')
                        : t('p4Customer.liveRadar.liveBlockedBody'),
                    variant: TypeVariant.caption,
                    color: c.feedback('danger700'),
                  ),
                  if (targetRoute != null) ...[
                    const SizedBox(height: Space.xs),
                    GestureDetector(
                      onTap: () => context.push(targetRoute),
                      child: AppText(
                        guard.hasUnpaidPayment
                            ? t('p4Customer.liveRadar.payNowCta')
                            : t('p4Customer.liveRadar.openVisitCta'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.extrabold,
                        color: c.feedback('danger700'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive Customer Live Radar Workspace:
/// - Active Broadcast Hero (dark emerald step tracker + ServerClock countdown + Boost + Cancel)
/// - Live Radar Map (`FlutterMap` expanding radius ring + caregiver pins)
/// - Incoming Caregiver Offers (`Accept` / `Decline`, Best Match badge, ETA bar)
/// - New Live Request Composer (Specialty, Urgent / Scheduled / Recurring, Dynamic FeeGuide, Notes)
class CustomerLiveRadarSection extends ConsumerStatefulWidget {
  const CustomerLiveRadarSection({
    super.key,
    this.initialSpecialty,
    this.initialAddressId,
    this.initialUrgent,
    this.showComposerWhenIdle = true,
  });

  final Specialty? initialSpecialty;
  final String? initialAddressId;
  final bool? initialUrgent;

  /// Home screen passes false to keep the home simple; emergency/request
  /// screen keeps the full composer visible when there is no active request.
  final bool showComposerWhenIdle;

  @override
  ConsumerState<CustomerLiveRadarSection> createState() =>
      _CustomerLiveRadarSectionState();
}

class _CustomerLiveRadarSectionState
    extends ConsumerState<CustomerLiveRadarSection> {
  late Specialty _specialty;
  bool _urgent = false;
  BookingType _bookingType = BookingType.single;
  String? _patientId;
  String? _addressId;
  String? _customFeePkr;
  DateTime _startDate = ServerClock.pktNow();
  DateTime? _endDate;
  final Set<int> _recurrenceDays = {1, 2, 3, 4, 5};
  late TimeOfDay _from;
  late TimeOfDay _to;
  final _notesCtrl = TextEditingController();

  bool _submitting = false;
  bool _boosting = false;
  bool _cancelling = false;
  String? _acceptingOfferId;
  String? _decliningOfferId;

  List<NearbyCaregiver> _nearbyOnline = const [];
  Timer? _tick;
  Timer? _poll;
  StreamSubscription<RealtimeEvent>? _rtSub;
  String? _nearbyKey;

  @override
  void initState() {
    super.initState();
    _specialty = widget.initialSpecialty ?? Specialty.doctor;
    _addressId = widget.initialAddressId;
    _urgent = widget.initialUrgent ?? false;
    final pktNow = ServerClock.pktNow();
    final def = _defaultPktWindow(pktNow);
    _from = def.$1;
    _to = def.$2;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted) return;
      if (ref.read(customerActiveRequestProvider).value != null) {
        ref.invalidate(customerActiveRequestProvider);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _rtSub = ref.read(realtimeServiceProvider).events.listen((ev) {
        if (!mounted) return;
        if (ev.event.startsWith('care_offer.') ||
            ev.event.startsWith('care_request.') ||
            ev.event == 'entity.updated') {
          ref.invalidate(customerActiveRequestProvider);
          ref.invalidate(customerBookingGuardProvider);
        }
      });
    });
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _tick?.cancel();
    _poll?.cancel();
    _rtSub?.cancel();
    super.dispose();
  }

  (TimeOfDay, TimeOfDay) _defaultPktWindow(DateTime d) {
    final now = ServerClock.pktNow();
    final isToday =
        d.year == now.year && d.month == now.month && d.day == now.day;
    if (!isToday) {
      return (
        const TimeOfDay(hour: 10, minute: 0),
        const TimeOfDay(hour: 11, minute: 0),
      );
    }
    final buffered = now.add(const Duration(minutes: 15));
    final rem = buffered.minute % 5;
    final rounded = rem == 0
        ? buffered
        : buffered.add(Duration(minutes: 5 - rem));
    if (rounded.day != now.day) {
      return (
        const TimeOfDay(hour: 23, minute: 45),
        const TimeOfDay(hour: 23, minute: 59),
      );
    }
    final end = rounded.add(const Duration(hours: 1));
    return (
      TimeOfDay(hour: rounded.hour, minute: rounded.minute),
      end.day != now.day
          ? const TimeOfDay(hour: 23, minute: 59)
          : TimeOfDay(hour: end.hour, minute: end.minute),
    );
  }

  String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  void _ensureNearbyLoaded(Address? addr, CareRequest? active) {
    final lat = active?.lat ?? double.tryParse(addr?.latitude ?? '');
    final lng = active?.lng ?? double.tryParse(addr?.longitude ?? '');
    if (lat == null || lng == null || lat == 0 || lng == 0) return;
    final key =
        '${lat.toStringAsFixed(3)}:${lng.toStringAsFixed(3)}:${active?.specialty ?? _specialty.wire}:${active?.currentRadiusMeters ?? 50000}';
    if (key == _nearbyKey) return;
    _nearbyKey = key;
    final sp = active != null
        ? Specialty.from(active.specialty)
        : _specialty;
    final reqRadius = active?.currentRadiusMeters ?? 50000;
    final fetchRadius = reqRadius < 50000 ? 50000 : reqRadius;
    ref
        .read(customerApiProvider)
        .caregiversNearby(
          lat,
          lng,
          specialty: sp,
          radiusMeters: fetchRadius,
        )
        .then((res) {
      if (mounted) setState(() => _nearbyOnline = res.items);
    }).catchError((_) {});
  }

  Future<void> _sendBroadcast({
    required PatientProfile? patient,
    required Address? address,
    required FeeGuide? guide,
  }) async {
    final t = ref.read(translateProvider);
    if (_submitting) return;
    if (patient == null) {
      AppToast.show(context, t('p4Customer.liveRadar.selectPatient'), error: true);
      return;
    }
    if (address == null) {
      AppToast.show(context, t('p4Customer.liveRadar.selectAddress'), error: true);
      return;
    }
    final effectiveFeePaisa = _customFeePkr != null
        ? (int.tryParse(_customFeePkr!.trim()) ?? 0) * 100
        : (guide?.suggestedRate ?? 200000);
    final minRate = guide?.minRate ?? 100000;
    if (effectiveFeePaisa < minRate) {
      AppToast.show(
        context,
        t('p4Customer.liveRadar.feeBelowMin', {'min': _formatPkr(minRate)}),
        error: true,
      );
      return;
    }

    if (!_urgent) {
      final startStr = pktDateKey(_startDate);
      if (_bookingType == BookingType.single &&
          isPktSlotInPast(startStr, _hhmm(_to))) {
        AppToast.show(context, t('p4Customer.book.pastTime'), error: true);
        return;
      }
      if (_bookingType == BookingType.recurring) {
        final endD = _endDate ?? _startDate.add(const Duration(days: 7));
        if (endD.isBefore(_startDate) || _recurrenceDays.isEmpty) {
          AppToast.show(context, t('p4Pay.book.pickRange'), error: true);
          return;
        }
      }
    }

    setState(() => _submitting = true);
    try {
      final startStr = pktDateKey(_startDate);
      final endD = _endDate ?? _startDate.add(const Duration(days: 7));
      final input = CreateCareRequestInput(
        patientId: patient.id,
        addressId: address.id,
        specialty: _specialty,
        bookingType: _urgent ? BookingType.single : _bookingType,
        isUrgent: _urgent,
        startDate: _urgent ? null : startStr,
        endDate: _urgent
            ? null
            : (_bookingType == BookingType.recurring
                ? pktDateKey(endD)
                : startStr),
        timeWindowStart: _urgent ? null : _hhmm(_from),
        timeWindowEnd: _urgent ? null : _hhmm(_to),
        recurrenceDays: (!_urgent && _bookingType == BookingType.recurring)
            ? (_recurrenceDays.toList()..sort())
            : null,
        offeredRate: effectiveFeePaisa,
        notes: _notesCtrl.text.trim(),
      );
      await ref.read(customerApiProvider).createCareRequest(input);
      if (!mounted) return;
      _notesCtrl.clear();
      _customFeePkr = null;
      ref.invalidate(customerActiveRequestProvider);
      ref.invalidate(customerBookingGuardProvider);
      AppToast.show(context, t('p4Customer.liveRadar.broadcastStarted'));
    } on ApiError catch (e) {
      if (!mounted) return;
      _handleStructuredError(e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _handleStructuredError(ApiError e) {
    final visitId = e.details?['visitId'] as String?;
    final bookingId = e.details?['bookingId'] as String?;
    if ((e.code == 'UNPAID_VISIT_PENDING' ||
            e.code == 'LIVE_VISIT_IN_PROGRESS') &&
        (visitId != null || bookingId != null)) {
      ref.invalidate(customerBookingGuardProvider);
      AppToast.show(context, e.message, error: true);
      context.push(
        visitId != null
            ? '/customer/visit/$visitId'
            : '/customer/booking/$bookingId',
      );
      return;
    }
    AppToast.show(context, e.message, error: true);
  }

  Future<void> _boost(CareRequest req, int deltaPaisa) async {
    if (_boosting) return;
    setState(() => _boosting = true);
    try {
      await ref
          .read(customerApiProvider)
          .boostCareRequestRate(req.id, req.offeredRate + deltaPaisa);
      if (!mounted) return;
      ref.invalidate(customerActiveRequestProvider);
      AppToast.show(
        context,
        ref.read(translateProvider)('p4Customer.liveRadar.fareBoosted'),
      );
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _boosting = false);
    }
  }

  Future<void> _cancelBroadcast(CareRequest req) async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    try {
      await ref.read(customerApiProvider).cancelCustomerRequest(req.id);
      if (!mounted) return;
      ref.invalidate(customerActiveRequestProvider);
      ref.invalidate(customerBookingGuardProvider);
      AppToast.show(
        context,
        ref.read(translateProvider)('p4Customer.liveRadar.broadcastCancelled'),
      );
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _acceptOffer(CareRequest req, String offerId) async {
    if (_acceptingOfferId != null) return;
    setState(() => _acceptingOfferId = offerId);
    try {
      final res = await ref
          .read(customerApiProvider)
          .acceptCareOffer(req.id, offerId);
      if (!mounted) return;
      ref.invalidate(customerActiveRequestProvider);
      ref.invalidate(customerBookingsProvider);
      ref.invalidate(customerBookingGuardProvider);
      AppToast.show(
        context,
        ref.read(translateProvider)('p4Customer.liveRadar.offerAccepted'),
      );
      context.push('/customer/booking/${res.bookingId}');
    } on ApiError catch (e) {
      if (mounted) _handleStructuredError(e);
    } finally {
      if (mounted) setState(() => _acceptingOfferId = null);
    }
  }

  Future<void> _declineOffer(CareRequest req, String offerId) async {
    if (_decliningOfferId != null) return;
    setState(() => _decliningOfferId = offerId);
    try {
      await ref
          .read(customerApiProvider)
          .declineCareOffer(req.id, offerId);
      if (!mounted) return;
      ref.invalidate(customerActiveRequestProvider);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _decliningOfferId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final activeReq = ref.watch(customerActiveRequestProvider).value;
    final patients =
        ref.watch(customerPatientsProvider).value ?? const <PatientProfile>[];
    final addresses =
        ref.watch(customerAddressesProvider).value ?? const <Address>[];
    final guard = ref.watch(customerBookingGuardProvider).value;

    final resolvedPatient = patients.isEmpty
        ? null
        : patients.firstWhere(
            (p) => p.id == _patientId,
            orElse: () => patients.first,
          );
    final resolvedAddress = addresses.isEmpty
        ? null
        : addresses.firstWhere(
            (a) => a.id == _addressId,
            orElse: () => addresses.first,
          );

    final feeGuide = ref
        .watch(customerFeeGuideProvider((
          specialty: _specialty,
          city: resolvedAddress?.city,
        )))
        .value;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ensureNearbyLoaded(resolvedAddress, activeReq);
    });

    final mapLat = activeReq?.lat ??
        double.tryParse(resolvedAddress?.latitude ?? '') ??
        31.5204;
    final mapLng = activeReq?.lng ??
        double.tryParse(resolvedAddress?.longitude ?? '') ??
        74.3587;
    final hasAddressCoords = activeReq != null ||
        (resolvedAddress != null &&
            (double.tryParse(resolvedAddress.latitude) ?? 0) != 0);

    if (activeReq == null && !widget.showComposerWhenIdle) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activeReq != null) ...[
          _ActiveBroadcastHero(
            req: activeReq,
            boosting: _boosting,
            cancelling: _cancelling,
            onBoost: (deltaPaisa) => _boost(activeReq, deltaPaisa),
            onCancel: () => _cancelBroadcast(activeReq),
          ),
          const SizedBox(height: Space.md),
        ],
        if (hasAddressCoords) ...[
          _CustomerRadarMap(
            lat: mapLat,
            lng: mapLng,
            radiusMeters: activeReq?.currentRadiusMeters ?? 500,
            broadcastActive: activeReq != null,
            nearby: _nearbyOnline,
            offers: activeReq?.offers ?? const [],
            radiusLabel: _radiusLabel(
              t,
              activeReq?.currentRadiusMeters ?? 500,
            ),
            onlineLabel: t('p4Customer.liveRadar.onlineCount', {
              'count': '${_nearbyOnline.length}',
            }),
          ),
          const SizedBox(height: Space.md),
        ],
        if (activeReq != null) ...[
          _OffersReceivedSection(
            req: activeReq,
            acceptingOfferId: _acceptingOfferId,
            decliningOfferId: _decliningOfferId,
            onAccept: (offerId) => _acceptOffer(activeReq, offerId),
            onDecline: (offerId) => _declineOffer(activeReq, offerId),
          ),
        ] else ...[
          const CustomerBookingGuardBanner(),
          _NewLiveRequestCard(
            specialty: _specialty,
            urgent: _urgent,
            bookingType: _bookingType,
            patients: patients,
            addresses: addresses,
            resolvedPatient: resolvedPatient,
            resolvedAddress: resolvedAddress,
            startDate: _startDate,
            endDate: _endDate,
            recurrenceDays: _recurrenceDays,
            from: _from,
            to: _to,
            guide: feeGuide,
            customFeePkr: _customFeePkr,
            notesCtrl: _notesCtrl,
            submitting: _submitting,
            blocked: guard?.isHardBlocked ?? false,
            onSpecialtyChanged: (sp) => setState(() {
              _specialty = sp;
              _customFeePkr = null;
            }),
            onUrgentChanged: (u) => setState(() => _urgent = u),
            onBookingTypeChanged: (bt) => setState(() => _bookingType = bt),
            onPatientChanged: (id) => setState(() => _patientId = id),
            onAddressChanged: (id) => setState(() => _addressId = id),
            onStartDateChanged: (d) => setState(() {
              _startDate = d;
              final def = _defaultPktWindow(d);
              _from = def.$1;
              _to = def.$2;
            }),
            onEndDateChanged: (d) => setState(() => _endDate = d),
            onToggleWeekday: (iso) => setState(() {
              if (!_recurrenceDays.add(iso) && _recurrenceDays.length > 1) {
                _recurrenceDays.remove(iso);
              }
            }),
            onFromChanged: (v) => setState(() => _from = v),
            onToChanged: (v) => setState(() => _to = v),
            onFeeChanged: (v) => setState(() => _customFeePkr = v),
            onSubmit: () => _sendBroadcast(
              patient: resolvedPatient,
              address: resolvedAddress,
              guide: feeGuide,
            ),
          ),
        ],
      ],
    );
  }
}

String _searchStageMessage(int radiusMeters, int offersCount) {
  if (offersCount > 0) {
    return '$offersCount specialist${offersCount == 1 ? '' : 's'} responded — review & confirm below';
  }
  if (radiusMeters <= 500) {
    return 'Checking nearest specialists within 500 m…';
  }
  if (radiusMeters <= 1000) {
    return 'Expanding radar to 1 km around you…';
  }
  if (radiusMeters <= 2000) {
    return 'Widening search to 2 km for a faster match…';
  }
  if (radiusMeters <= 5000) {
    return 'Searching verified specialists within 5 km…';
  }
  if (radiusMeters < 50000) {
    return 'Expanding across nearby areas (${(radiusMeters / 1000).round()} km)…';
  }
  return 'Searching all available specialists across your city…';
}

class _ActiveBroadcastHero extends ConsumerWidget {
  const _ActiveBroadcastHero({
    required this.req,
    required this.boosting,
    required this.cancelling,
    required this.onBoost,
    required this.onCancel,
  });

  final CareRequest req;
  final bool boosting;
  final bool cancelling;
  final ValueChanged<int> onBoost;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final sp = Specialty.from(req.specialty);
    final countdown = _countdownMMSS(req.expiresAt);
    final patientName = req.patient?.name ?? '';

    Future<void> promptRaiseFare() async {
      final currentPkr = (req.offeredRate / 100).round();
      final newPkr = await showModalBottomSheet<int>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: context.care.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _RaiseFareSheet(currentPkr: currentPkr),
      );
      if (newPkr != null && newPkr > currentPkr) {
        // Wait for the bottom-sheet pop animation to finish cleanly before
        // triggering a parent rebuild / toast overlay.
        await Future<void>.delayed(const Duration(milliseconds: 220));
        onBoost((newPkr - currentPkr) * 100);
      }
    }

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CareColors.brandFixed(900),
            CareColors.brandFixed(800),
          ],
        ),
        borderRadius: BorderRadius.circular(Radii.xl),
        boxShadow: [
          BoxShadow(
            color: CareColors.brandFixed(900).withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_specialtyLabel(t, sp).toUpperCase()} · ${req.isUrgent ? t('p4Customer.liveRadar.urgentNow') : (req.startDate ?? '')}',
                      style: const TextStyle(
                        color: Color(0xFF6EE7B7),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t('p4Customer.liveRadar.heroTitle', {
                        'count': '${req.offers.length}',
                        'patient': patientName,
                      }),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${req.city} · ${_formatPkr(req.offeredRate)}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _searchStageMessage(
                          req.currentRadiusMeters, req.offers.length),
                      style: const TextStyle(
                        color: Color(0xFFA7F3D0),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFFBBF24),
                    width: 3,
                  ),
                ),
                child: Text(
                  countdown,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF34D399),
                    foregroundColor: const Color(0xFF06241E),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                  ),
                  onPressed: boosting ? null : promptRaiseFare,
                  icon: const Icon(LucideIcons.trendingUp, size: 15),
                  label: const Text('Raise Fare',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side:
                        BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                  ),
                  onPressed: cancelling ? null : onCancel,
                  icon: const Icon(LucideIcons.x, size: 15),
                  label: Text(
                    t('p4Customer.liveRadar.cancelBroadcast'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RaiseFareSheet extends StatefulWidget {
  const _RaiseFareSheet({required this.currentPkr});
  final int currentPkr;

  @override
  State<_RaiseFareSheet> createState() => _RaiseFareSheetState();
}

class _RaiseFareSheetState extends State<_RaiseFareSheet> {
  late final TextEditingController _ctrl;
  String? _errText;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.currentPkr + 200}');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final v = int.tryParse(_ctrl.text.trim());
    if (v == null || v <= widget.currentPkr) {
      setState(() {
        _errText = 'Enter an amount higher than PKR ${widget.currentPkr}';
      });
      return;
    }
    if (v > 500000) {
      setState(() {
        _errText = 'Enter an amount up to PKR 500,000';
      });
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        Space.md,
        Space.lg,
        MediaQuery.viewInsetsOf(context).bottom + Space.xl,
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
                color: c.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          const AppText(
            'Raise Fare',
            variant: TypeVariant.title,
            weight: AppFontWeight.extrabold,
          ),
          const SizedBox(height: 4),
          AppText(
            'Current offer: PKR ${widget.currentPkr}',
            variant: TypeVariant.small,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.lg),
          TextField(
            controller: _ctrl,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) {
              if (_errText != null) setState(() => _errText = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'New offer (PKR)',
              prefixText: 'PKR ',
              errorText: _errText,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: Space.lg),
          AppButton(
            label: 'Update Fare',
            block: true,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _CustomerRadarMap extends StatefulWidget {
  const _CustomerRadarMap({
    required this.lat,
    required this.lng,
    required this.radiusMeters,
    required this.broadcastActive,
    required this.nearby,
    required this.offers,
    required this.radiusLabel,
    required this.onlineLabel,
  });

  final double lat;
  final double lng;
  final int radiusMeters;
  final bool broadcastActive;
  final List<NearbyCaregiver> nearby;
  final List<CareOfferWithCaregiver> offers;
  final String radiusLabel;
  final String onlineLabel;

  @override
  State<_CustomerRadarMap> createState() => _CustomerRadarMapState();
}

class _CustomerRadarMapState extends State<_CustomerRadarMap>
    with SingleTickerProviderStateMixin {
  final _ctrl = MapController();
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  ll.LatLng _spreadPoint(double lat, double lng, int dupIndex, int groupSize) {
    if (groupSize <= 1) return ll.LatLng(lat, lng);
    final angle = (2 * math.pi * dupIndex) / groupSize - math.pi / 4;
    final radiusDeg =
        0.0085 + (groupSize > 2 ? (groupSize - 2) * 0.0018 : 0.0);
    return ll.LatLng(
      lat + math.sin(angle) * radiusDeg * 0.78,
      lng + math.cos(angle) * radiusDeg,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final center = ll.LatLng(widget.lat, widget.lng);
    final urlTemplate = c.isDark
        ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png'
        : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

    // Bucket nearby/co-located pins (~110m grid) and spread them into a clean
    // ring so ETA pills never overlap on top of each other.
    final offerCgIds = widget.offers.map((o) => o.caregiverId).toSet();
    final rawPins = <({
      double lat,
      double lng,
      int etaMinutes,
      bool isOffer,
    })>[
      for (final o in widget.offers)
        if (o.caregiverLat != null && o.caregiverLng != null)
          (
            lat: o.caregiverLat!,
            lng: o.caregiverLng!,
            etaMinutes: o.etaMinutes,
            isOffer: true,
          ),
      for (final cg in widget.nearby)
        if (!offerCgIds.contains(cg.caregiver.id) &&
            cg.lat != null &&
            cg.lng != null)
          (
            lat: cg.lat!,
            lng: cg.lng!,
            etaMinutes: cg.etaMinutes.round(),
            isOffer: false,
          ),
    ];

    final buckets = <String, List<int>>{};
    for (var i = 0; i < rawPins.length; i++) {
      final p = rawPins[i];
      final key = '${(p.lat * 1000).round()}:${(p.lng * 1000).round()}';
      buckets.putIfAbsent(key, () => []).add(i);
    }

    final placedPins = <({ll.LatLng pt, int etaMinutes, bool isOffer})>[];
    for (final indices in buckets.values) {
      for (var j = 0; j < indices.length; j++) {
        final p = rawPins[indices[j]];
        placedPins.add((
          pt: _spreadPoint(p.lat, p.lng, j, indices.length),
          etaMinutes: p.etaMinutes < 1 ? 1 : p.etaMinutes,
          isOffer: p.isOffer,
        ));
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.card),
      child: Container(
        height: widget.broadcastActive ? 380 : 210,
        decoration: BoxDecoration(
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _ctrl,
              options: MapOptions(
                initialCenter: center,
                initialZoom: widget.radiusMeters <= 1000
                    ? 14.8
                    : widget.radiusMeters <= 3000
                        ? 13.6
                        : widget.radiusMeters >= 15000
                            ? 11.4
                            : 12.6,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: urlTemplate,
                  subdomains: c.isDark ? const ['a', 'b', 'c', 'd'] : const [],
                  userAgentPackageName: 'pk.caresaath.careflutter',
                ),
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: center,
                      radius: widget.radiusMeters.toDouble(),
                      useRadiusInMeter: true,
                      color: (widget.broadcastActive
                              ? c.brand(600)
                              : c.brand(500))
                          .withValues(alpha: 0.09),
                      borderColor: c.brand(700).withValues(alpha: 0.45),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: center,
                      width: 24,
                      height: 24,
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.text,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                    for (final item in placedPins)
                      Marker(
                        point: item.pt,
                        width: 78,
                        height: 54,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: item.isOffer ? Colors.white : c.brand(700),
                                borderRadius:
                                    BorderRadius.circular(Radii.pill),
                                border: Border.all(
                                  color: item.isOffer
                                      ? c.brand(700)
                                      : Colors.white,
                                  width: 1.2,
                                ),
                              ),
                              child: Text(
                                '${item.etaMinutes} min far',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: item.isOffer
                                      ? c.brand(800)
                                      : Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            _PulsingMedicalPin(
                              animation: _pulseCtrl,
                              color: item.isOffer
                                  ? c.accent(500)
                                  : c.brand(700),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
            Positioned.directional(
              textDirection: Directionality.of(context),
              top: 10,
              start: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: c.surface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(color: c.border),
                ),
                child: AppText(
                  '${widget.radiusLabel} · ${widget.onlineLabel}',
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PulsingMedicalPin extends StatelessWidget {
  const _PulsingMedicalPin({required this.animation, required this.color});
  final Animation<double> animation;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: AnimatedBuilder(
        animation: animation,
        builder: (_, _) {
          final t = animation.value;
          final ringSize = 20 + (12 * t);
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: ringSize,
                height: ringSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF10B981).withValues(alpha: (1 - t) * 0.45),
                ),
              ),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x44000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  LucideIcons.stethoscope,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _OffersReceivedSection extends ConsumerWidget {
  const _OffersReceivedSection({
    required this.req,
    required this.acceptingOfferId,
    required this.decliningOfferId,
    required this.onAccept,
    required this.onDecline,
  });

  final CareRequest req;
  final String? acceptingOfferId;
  final String? decliningOfferId;
  final ValueChanged<String> onAccept;
  final ValueChanged<String> onDecline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            AppText(
              '${t('p4Customer.liveRadar.offersTitle')} (${req.offers.length})',
              variant: TypeVariant.body,
              weight: AppFontWeight.extrabold,
            ),
            AppText(
              t('p4Customer.liveRadar.sortedBestMatch'),
              variant: TypeVariant.caption,
              color: c.textMuted,
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        if (req.offers.isEmpty)
          Container(
            padding: const EdgeInsets.all(Space.lg),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: c.border),
            ),
            child: AppText(
              t('p4Customer.liveRadar.waitingOffers'),
              variant: TypeVariant.small,
              color: c.textMuted,
              align: TextAlign.center,
            ),
          )
        else
          for (var i = 0; i < req.offers.length; i++) ...[
            if (i > 0) const SizedBox(height: Space.sm),
            _OfferCard(
              offer: req.offers[i],
              requestRate: req.offeredRate,
              isBestMatch: i == 0,
              accepting: acceptingOfferId == req.offers[i].id,
              declining: decliningOfferId == req.offers[i].id,
              busyAny: acceptingOfferId != null || decliningOfferId != null,
              onAccept: () => onAccept(req.offers[i].id),
              onDecline: () => onDecline(req.offers[i].id),
            ),
          ],
      ],
    );
  }
}

class _OfferCard extends ConsumerWidget {
  const _OfferCard({
    required this.offer,
    required this.requestRate,
    required this.isBestMatch,
    required this.accepting,
    required this.declining,
    required this.busyAny,
    required this.onAccept,
    required this.onDecline,
  });

  final CareOfferWithCaregiver offer;
  final int requestRate;
  final bool isBestMatch;
  final bool accepting;
  final bool declining;
  final bool busyAny;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final cg = offer.caregiver;
    final km = (offer.distanceMeters / 1000).toStringAsFixed(1);
    final etaFraction = (1.0 - (offer.etaMinutes / 45.0)).clamp(0.15, 0.95);
    final matched = offer.offeredRate <= requestRate;
    final sp = Specialty.from(cg.specialty);

    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(
          color: isBestMatch ? c.brand(600) : c.border,
          width: isBestMatch ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: c.brand(700),
                child: Text(
                  cg.fullName.isEmpty
                      ? 'C'
                      : cg.fullName.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AppText(cg.fullName, weight: AppFontWeight.bold),
                        if (isBestMatch)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.accent(50),
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: AppText(
                              t('p4Customer.liveRadar.bestMatch'),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: c.accent(700),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    AppText(
                      '${_specialtyLabel(t, sp)} · ★ ${cg.ratingAverage} (${cg.ratingCount}) · $km km',
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: etaFraction,
                              minHeight: 5,
                              backgroundColor: c.surfaceMuted,
                              valueColor: AlwaysStoppedAnimation(c.brand(700)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppText(
                          '~${offer.etaMinutes} min',
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.semibold,
                          color: c.textMuted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppText(
                    _formatPkr(offer.offeredRate),
                    weight: AppFontWeight.extrabold,
                    numeric: true,
                  ),
                  AppText(
                    matched
                        ? t('p4Customer.liveRadar.matchedFare')
                        : t('p4Customer.liveRadar.counterFare'),
                    variant: TypeVariant.caption,
                    color: c.textSubtle,
                  ),
                ],
              ),
            ],
          ),
          if ((offer.note ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            Container(
              padding: const EdgeInsets.all(Space.sm),
              decoration: BoxDecoration(
                color: c.surfaceMuted,
                borderRadius: BorderRadius.circular(Radii.sm),
              ),
              child: AppText(
                offer.note!,
                variant: TypeVariant.caption,
                color: c.textMuted,
              ),
            ),
          ],
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: t('p4Customer.liveRadar.declineOffer'),
                  variant: ButtonVariant.secondary,
                  loading: declining,
                  onPressed: busyAny ? null : onDecline,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppButton(
                  label: t('p4Customer.liveRadar.acceptOffer'),
                  loading: accepting,
                  onPressed: busyAny ? null : onAccept,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NewLiveRequestCard extends ConsumerStatefulWidget {
  const _NewLiveRequestCard({
    required this.specialty,
    required this.urgent,
    required this.bookingType,
    required this.patients,
    required this.addresses,
    required this.resolvedPatient,
    required this.resolvedAddress,
    required this.startDate,
    required this.endDate,
    required this.recurrenceDays,
    required this.from,
    required this.to,
    required this.guide,
    required this.customFeePkr,
    required this.notesCtrl,
    required this.submitting,
    required this.blocked,
    required this.onSpecialtyChanged,
    required this.onUrgentChanged,
    required this.onBookingTypeChanged,
    required this.onPatientChanged,
    required this.onAddressChanged,
    required this.onStartDateChanged,
    required this.onEndDateChanged,
    required this.onToggleWeekday,
    required this.onFromChanged,
    required this.onToChanged,
    required this.onFeeChanged,
    required this.onSubmit,
  });

  final Specialty specialty;
  final bool urgent;
  final BookingType bookingType;
  final List<PatientProfile> patients;
  final List<Address> addresses;
  final PatientProfile? resolvedPatient;
  final Address? resolvedAddress;
  final DateTime startDate;
  final DateTime? endDate;
  final Set<int> recurrenceDays;
  final TimeOfDay from;
  final TimeOfDay to;
  final FeeGuide? guide;
  final String? customFeePkr;
  final TextEditingController notesCtrl;
  final bool submitting;
  final bool blocked;
  final ValueChanged<Specialty> onSpecialtyChanged;
  final ValueChanged<bool> onUrgentChanged;
  final ValueChanged<BookingType> onBookingTypeChanged;
  final ValueChanged<String> onPatientChanged;
  final ValueChanged<String> onAddressChanged;
  final ValueChanged<DateTime> onStartDateChanged;
  final ValueChanged<DateTime> onEndDateChanged;
  final ValueChanged<int> onToggleWeekday;
  final ValueChanged<TimeOfDay> onFromChanged;
  final ValueChanged<TimeOfDay> onToChanged;
  final ValueChanged<String> onFeeChanged;
  final VoidCallback onSubmit;

  @override
  ConsumerState<_NewLiveRequestCard> createState() =>
      _NewLiveRequestCardState();
}

class _NewLiveRequestCardState extends ConsumerState<_NewLiveRequestCard> {
  final _feeInputCtrl = TextEditingController();
  bool _showWhoWhere = false;
  bool _showNotes = false;

  @override
  void dispose() {
    _feeInputCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final guide = widget.guide;
    final presets = guide?.presets ?? const [150000, 200000, 300000];
    final suggestedPaisa = guide?.suggestedRate ?? presets.first;
    final activePaisa = widget.customFeePkr != null
        ? (int.tryParse(widget.customFeePkr!.trim()) ?? 0) * 100
        : suggestedPaisa;

    if (widget.customFeePkr == null) {
      final defText = (suggestedPaisa / 100).round().toString();
      if (_feeInputCtrl.text != defText) _feeInputCtrl.text = defText;
    }

    const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppText(
            t('p4Customer.liveRadar.composerTitle'),
            variant: TypeVariant.lead,
            weight: AppFontWeight.extrabold,
          ),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            children: [
              for (final sp in Specialty.values)
                GestureDetector(
                  onTap: () => widget.onSpecialtyChanged(sp),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: widget.specialty == sp
                          ? c.brand(800)
                          : c.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.pill),
                      border: Border.all(
                        color: widget.specialty == sp
                            ? c.brand(800)
                            : c.border,
                      ),
                    ),
                    child: AppText(
                      _specialtyLabel(t, sp),
                      variant: TypeVariant.small,
                      weight: AppFontWeight.bold,
                      color: widget.specialty == sp ? Colors.white : c.text,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.sm,
            ),
            decoration: BoxDecoration(
              color: widget.urgent ? c.brand(50) : c.surfaceMuted,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(
                color: widget.urgent ? c.brand(300) : c.border,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        t('p4Customer.liveRadar.urgentToggleTitle'),
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold,
                      ),
                      AppText(
                        t('p4Customer.liveRadar.urgentToggleSub'),
                        variant: TypeVariant.caption,
                        color: c.textMuted,
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: widget.urgent,
                  activeTrackColor: c.brand(700),
                  onChanged: widget.onUrgentChanged,
                ),
              ],
            ),
          ),
          if (!widget.urgent) ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: c.surfaceMuted,
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          widget.onBookingTypeChanged(BookingType.single),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: widget.bookingType == BookingType.single
                              ? c.brand(700)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(Radii.sm),
                        ),
                        child: Center(
                          child: AppText(
                            t('p4Pay.book.type.single'),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            color: widget.bookingType == BookingType.single
                                ? Colors.white
                                : c.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: GestureDetector(
                      onTap: () =>
                          widget.onBookingTypeChanged(BookingType.recurring),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: widget.bookingType == BookingType.recurring
                              ? c.brand(700)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(Radii.sm),
                        ),
                        child: Center(
                          child: AppText(
                            t('p4Pay.book.type.recurring'),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            color: widget.bookingType == BookingType.recurring
                                ? Colors.white
                                : c.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Expanded(
                  child: AppDateField(
                    label: t('p4Pay.book.startDate'),
                    value: widget.startDate,
                    firstDate: ServerClock.pktNow(),
                    lastDate:
                        ServerClock.pktNow().add(const Duration(days: 60)),
                    onChanged: widget.onStartDateChanged,
                  ),
                ),
                if (widget.bookingType == BookingType.recurring) ...[
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: AppDateField(
                      label: t('p4Pay.book.endDate'),
                      value: widget.endDate ??
                          widget.startDate.add(const Duration(days: 7)),
                      firstDate: widget.startDate,
                      lastDate:
                          ServerClock.pktNow().add(const Duration(days: 60)),
                      onChanged: widget.onEndDateChanged,
                    ),
                  ),
                ],
              ],
            ),
            if (widget.bookingType == BookingType.recurring) ...[
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(weekdayShort[d - 1]),
                      selected: widget.recurrenceDays.contains(d),
                      onSelected: (_) => widget.onToggleWeekday(d),
                    ),
                ],
              ),
            ],
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: widget.from,
                      );
                      if (picked != null) widget.onFromChanged(picked);
                    },
                    icon: const Icon(LucideIcons.clock, size: 15),
                    label: Text(formatTimeOfDay12(widget.from)),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: widget.to,
                      );
                      if (picked != null) widget.onToChanged(picked);
                    },
                    icon: const Icon(LucideIcons.clock, size: 15),
                    label: Text(formatTimeOfDay12(widget.to)),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: Space.md),
          if (widget.patients.isEmpty)
            AppButton(
              label: t('p4Customer.book.addPatient'),
              variant: ButtonVariant.secondary,
              onPressed: () => context.push('/customer/account/patients'),
            )
          else if (widget.addresses.isEmpty)
            AppButton(
              label: t('p4Customer.book.addAddress'),
              variant: ButtonVariant.secondary,
              onPressed: () => context.push('/customer/account/addresses'),
            )
          else
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.surfaceMuted,
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(LucideIcons.user, size: 14, color: c.brand(700)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: AppText(
                          widget.resolvedPatient?.name ?? '—',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      AppText('·', variant: TypeVariant.small, color: c.textMuted),
                      const SizedBox(width: 6),
                      Icon(LucideIcons.mapPin, size: 14, color: c.brand(700)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: AppText(
                          widget.resolvedAddress?.label?.isNotEmpty == true
                              ? widget.resolvedAddress!.label!
                              : (widget.resolvedAddress?.addressLine ?? '—'),
                          variant: TypeVariant.small,
                          color: c.textMuted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!_showWhoWhere &&
                          (widget.patients.length > 1 ||
                              widget.addresses.length > 1))
                        GestureDetector(
                          onTap: () => setState(() => _showWhoWhere = true),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: AppText(
                              'Change',
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: c.brand(700),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (_showWhoWhere) ...[
                    const SizedBox(height: Space.md),
                    AppSelectField<String>(
                      label: t('p4Customer.book.patient'),
                      title: t('p4Customer.book.patient'),
                      placeholder: t('p4Customer.liveRadar.selectPatient'),
                      value: widget.resolvedPatient?.id,
                      options: [
                        for (final p in widget.patients)
                          (value: p.id, label: p.name),
                      ],
                      onChanged: widget.onPatientChanged,
                    ),
                    const SizedBox(height: Space.sm),
                    AppSelectField<String>(
                      label: t('p4Customer.book.address'),
                      title: t('p4Customer.book.address'),
                      placeholder: t('p4Customer.liveRadar.selectAddress'),
                      value: widget.resolvedAddress?.id,
                      options: [
                        for (final a in widget.addresses)
                          (
                            value: a.id,
                            label: (a.label?.isNotEmpty == true)
                                ? '${a.label!} — ${a.addressLine}'
                                : a.addressLine,
                          ),
                      ],
                      onChanged: widget.onAddressChanged,
                    ),
                    const SizedBox(height: Space.md),
                    AppButton(
                      label: 'Done',
                      variant: ButtonVariant.secondary,
                      block: true,
                      onPressed: () =>
                          setState(() => _showWhoWhere = false),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: Space.md),
          AppText(
            t('p4Customer.liveRadar.yourOfferLabel'),
            variant: TypeVariant.caption,
            weight: AppFontWeight.bold,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.xs),
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            children: [
              for (final preset in presets)
                GestureDetector(
                  onTap: () {
                    final rText = (preset / 100).round().toString();
                    _feeInputCtrl.text = rText;
                    widget.onFeeChanged(rText);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: activePaisa == preset
                          ? c.brand(800)
                          : c.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.pill),
                      border: Border.all(
                        color: activePaisa == preset
                            ? c.brand(800)
                            : c.border,
                      ),
                    ),
                    child: AppText(
                      _formatPkr(preset),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: activePaisa == preset ? Colors.white : c.text,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.xs),
          AppTextField(
            controller: _feeInputCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            hint: 'PKR',
            onChanged: widget.onFeeChanged,
          ),
          if (guide != null) ...[
            const SizedBox(height: 4),
            AppText(
              t('p4Customer.liveRadar.marketRange', {
                'min': _formatPkr(guide.minRate),
                'max': _formatPkr(guide.maxRate),
              }),
              variant: TypeVariant.caption,
              color: c.textMuted,
            ),
          ],
          const SizedBox(height: Space.md),
          if (_showNotes || widget.notesCtrl.text.trim().isNotEmpty)
            AppTextField(
              label: t('p4Customer.liveRadar.symptomsLabel'),
              hint: t('p4Customer.liveRadar.symptomsHint'),
              controller: widget.notesCtrl,
              maxLines: 2,
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: () => setState(() => _showNotes = true),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.plus, size: 15, color: c.brand(700)),
                      const SizedBox(width: 6),
                      AppText(
                        t('p4Customer.liveRadar.symptomsLabel'),
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold,
                        color: c.brand(700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: Space.lg),
          AppButton(
            label: t('p4Customer.liveRadar.sendLiveRequest'),
            icon: LucideIcons.radio,
            block: true,
            loading: widget.submitting,
            onPressed:
                (widget.submitting || widget.blocked) ? null : widget.onSubmit,
          ),
        ],
      ),
    );
  }
}
