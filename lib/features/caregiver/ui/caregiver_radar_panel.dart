import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../teleconsultation/data/teleconsult_api.dart';
import '../data/caregiver_providers.dart';
import '../domain/care_request.dart';
import '../domain/enums.dart';
import 'cg_profile_screen.dart';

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

String _specialtyLabel(Translate t, String wire) {
  final s = Specialty.fromWire(wire);
  return switch (s) {
    Specialty.nursing => t('p4Caregiver.service.nursing'),
    Specialty.physiotherapy => t('p4Caregiver.service.physiotherapy'),
    Specialty.postSurgeryCare => t('p4Caregiver.service.postSurgeryCare'),
    Specialty.elderlyCare => t('p4Caregiver.service.elderlyCare'),
    Specialty.doctor => t('p4Caregiver.service.doctor'),
  };
}

String _countdownLabel(String isoExpiresAt) {
  final exp = DateTime.tryParse(isoExpiresAt)?.toUtc();
  if (exp == null) return '';
  final diff = exp.difference(ServerClock.nowUtc());
  if (diff.isNegative) return '00:00';
  final mins = diff.inMinutes.clamp(0, 99);
  final secs = (diff.inSeconds % 60).clamp(0, 59);
  return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')} left';
}

/// Top status cards for caregivers:
/// 1) **Active now** RTL-aware slide toggle (captures GPS via [LocationService],
///    never spoofs coordinates on denial, and locks offline during a live visit).
/// 2) **Emergency visits** independent switch for urgent/immediate requests.
class CaregiverRadarStatusCards extends ConsumerStatefulWidget {
  const CaregiverRadarStatusCards({super.key});

  @override
  ConsumerState<CaregiverRadarStatusCards> createState() =>
      _CaregiverRadarStatusCardsState();
}

class _CaregiverRadarStatusCardsState
    extends ConsumerState<CaregiverRadarStatusCards> {
  bool _togglingActive = false;
  bool _togglingUrgent = false;
  bool _togglingTeleconsult = false;
  bool? _optimisticActive;
  bool? _optimisticEmergency;
  bool? _optimisticTeleconsult;
  StreamSubscription<RealtimeEvent>? _rtSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _rtSub = ref.read(realtimeServiceProvider).events.listen((ev) {
        if (!mounted) return;
        if (ev.event == 'caregiver.presence') {
          ref.invalidate(caregiverProfileProvider);
          ref.invalidate(caregiverRadarProvider);
        }
      });
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    super.dispose();
  }

  static const _cityCenters = <String, ({double lat, double lng})>{
    'Lahore': (lat: 31.5204, lng: 74.3587),
    'Karachi': (lat: 24.8607, lng: 67.0011),
    'Islamabad': (lat: 33.6844, lng: 73.0479),
    'Rawalpindi': (lat: 33.5651, lng: 73.0169),
  };

  ({double lat, double lng})? _fallbackCityCenter() {
    final cities = ref.read(caregiverProfileProvider).value?.profile.serviceAreaCities ?? const <String>[];
    for (final city in cities) {
      final c = _cityCenters[city];
      if (c != null) return c;
    }
    return null;
  }

  Future<void> _refreshRadarAndProfile() async {
    await Future.wait<void>([
      ref
          .refresh(caregiverProfileProvider.future)
          .then<void>((_) {})
          .catchError((_) {}),
      ref
          .refresh(caregiverRadarProvider.future)
          .then<void>((_) {})
          .catchError((_) {}),
    ]);
  }

  Future<void> _goOnlineWithCoords(double lat, double lng) async {
    final t = ref.read(translateProvider);
    final api = ref.read(caregiverApiProvider);
    await api.updateLocation(lat, lng);
    if (!mounted) return;
    await _refreshRadarAndProfile();
    if (!mounted) return;
    AppToast.show(context, t('p4Caregiver.radar.onlineToast'));
  }

  Future<void> _setActive(bool next, bool hasLiveVisit) async {
    if (_togglingActive) return;
    final t = ref.read(translateProvider);
    if (!next && hasLiveVisit) {
      AppToast.show(
        context,
        t('p4Caregiver.radar.activeVisitLock'),
        error: true,
      );
      return;
    }

    setState(() {
      _togglingActive = true;
      _optimisticActive = next;
    });
    try {
      final api = ref.read(caregiverApiProvider);
      if (!next) {
        await api.stopLocation();
        if (!mounted) return;
        await _refreshRadarAndProfile();
        if (!mounted) return;
        AppToast.show(context, t('p4Caregiver.radar.offlineToast'));
      } else {
        LocationFailure? fail;
        final loc = await ref
            .read(locationServiceProvider)
            .current(onError: (f) => fail = f)
            .timeout(const Duration(seconds: 6), onTimeout: () => null);
        if (!mounted) return;
        if (loc == null) {
          final fallback = _fallbackCityCenter();
          final primaryCity = ref.read(caregiverProfileProvider).value?.profile.serviceAreaCities.isNotEmpty == true
              ? ref.read(caregiverProfileProvider).value!.profile.serviceAreaCities.first
              : null;
          if (fallback != null && primaryCity != null) {
            final useCity = await showDialog<bool>(
              context: context,
              builder: (dctx) => AlertDialog(
                title: Text(t('p4Caregiver.radar.gpsRequired')),
                content: Text(fail?.message ?? t('p4Caregiver.radar.gpsRequired')),
                actions: [
                  TextButton(onPressed: () => Navigator.of(dctx).pop(false), child: Text(t('common.cancel'))),
                  FilledButton(
                    onPressed: () => Navigator.of(dctx).pop(true),
                    child: Text(t.has('p4Caregiver.radar.useCityCenter') ? t('p4Caregiver.radar.useCityCenter', {'city': primaryCity}) : primaryCity),
                  ),
                ],
              ),
            );
            if (useCity == true && mounted) {
              await _goOnlineWithCoords(fallback.lat, fallback.lng);
            } else if (mounted) {
              setState(() => _optimisticActive = null);
            }
          } else {
            if (mounted) setState(() => _optimisticActive = null);
            AppToast.show(
              context,
              fail?.message ?? t('p4Caregiver.radar.gpsRequired'),
              error: true,
            );
          }
          return;
        }
        await _goOnlineWithCoords(loc.lat, loc.lng);
      }
    } on ApiError catch (e) {
      if (mounted) {
        setState(() => _optimisticActive = null);
        AppToast.show(context, e.message, error: true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _optimisticActive = null);
        AppToast.show(
          context,
          ref.read(translateProvider)('p4Caregiver.radar.gpsRequired'),
          error: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _togglingActive = false;
          _optimisticActive = null;
        });
      }
    }
  }

  Future<void> _setEmergencyVisits(bool next) async {
    if (_togglingUrgent) return;
    setState(() {
      _togglingUrgent = true;
      _optimisticEmergency = next;
    });
    try {
      await ref.read(caregiverApiProvider).setAvailableNow(next);
      if (!mounted) return;
      await _refreshRadarAndProfile();
    } on ApiError catch (e) {
      if (mounted) {
        setState(() => _optimisticEmergency = null);
        AppToast.show(context, e.message, error: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _togglingUrgent = false;
          _optimisticEmergency = null;
        });
      }
    }
  }

  Future<void> _setTeleconsult(bool next) async {
    if (_togglingTeleconsult) return;
    setState(() {
      _togglingTeleconsult = true;
      _optimisticTeleconsult = next;
    });
    try {
      await ref
          .read(caregiverTeleconsultApiProvider)
          .updateAvailability(acceptingTeleconsult: next);
      if (!mounted) return;
      ref.invalidate(caregiverProfileProvider);
      AppToast.show(
        context,
        next ? 'Teleconsultation enabled.' : 'Teleconsultation paused.',
      );
    } on ApiError catch (e) {
      if (mounted) {
        setState(() => _optimisticTeleconsult = null);
        AppToast.show(context, e.message, error: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _togglingTeleconsult = false;
          _optimisticTeleconsult = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final profile = ref.watch(caregiverProfileProvider).value;
    final radar = ref.watch(caregiverRadarProvider).value;
    final hasLiveVisit = ref.watch(caregiverHasLiveVisitProvider).value ?? false;

    final isApproved =
        profile?.profile.verificationStatus == VerificationStatus.approved;
    final isDoctor = profile?.profile.specialty == Specialty.doctor;
    final isActive = _optimisticActive ??
        ((radar?.online ?? false) || (profile?.locationActive ?? false));
    final emergencyOn =
        _optimisticEmergency ?? (profile?.acceptingImmediate ?? false);
    final teleconsultOn =
        _optimisticTeleconsult ?? (profile?.acceptingTeleconsult ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(Space.sm + 4),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isActive ? c.brand(700) : c.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.sm),
                    ),
                    child: Icon(
                      LucideIcons.radio,
                      size: 16,
                      color: isActive ? Colors.white : c.textMuted,
                    ),
                  ),
                  const SizedBox(width: Space.sm + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppText(
                          t('p4Caregiver.radar.activeNowTitle'),
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                        ),
                        AppText(
                          hasLiveVisit
                              ? t('p4Caregiver.radar.activeVisitLock')
                              : isActive
                                  ? t('p4Caregiver.radar.activeNowLive')
                                  : t('p4Caregiver.radar.activeNowHint'),
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? c.feedback('success50')
                          : c.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isActive
                                ? c.feedback('success600')
                                : c.textSubtle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        AppText(
                          isActive
                              ? t('p4Caregiver.radar.onlineBadge')
                              : t('p4Caregiver.radar.offlineBadge'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: isActive
                              ? c.feedback('success700')
                              : c.textMuted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.sm + 2),
              CaregiverSlideToToggle(
                active: isActive,
                loading: _togglingActive,
                disabled: _togglingActive || !isApproved,
                lockedOffline: hasLiveVisit,
                activateLabel: t('p4Caregiver.radar.slideToGoOnline'),
                deactivateLabel: t('p4Caregiver.radar.slideToGoOffline'),
                onToggle: (next) => _setActive(next, hasLiveVisit),
              ),
              if (profile != null && !isApproved) ...[
                const SizedBox(height: Space.xs),
                AppText(
                  t('p4Caregiver.radar.approvalRequired'),
                  variant: TypeVariant.caption,
                  color: c.accent(700),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.sm + 2,
                  vertical: Space.sm,
                ),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(Radii.card),
                  border: Border.all(
                    color: emergencyOn ? c.brand(300) : c.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: emergencyOn ? c.brand(50) : c.surfaceMuted,
                            borderRadius: BorderRadius.circular(Radii.sm),
                          ),
                          child: Icon(
                            LucideIcons.zap,
                            size: 14,
                            color: emergencyOn ? c.brand(700) : c.textMuted,
                          ),
                        ),
                        const Spacer(),
                        SizedBox(
                          height: 28,
                          child: Transform.scale(
                            scale: 0.78,
                            alignment: Alignment.centerRight,
                            child: Switch.adaptive(
                              value: emergencyOn,
                              activeTrackColor: c.brand(700),
                              onChanged: (_togglingUrgent || profile == null)
                                  ? null
                                  : _setEmergencyVisits,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const AppText(
                      'Emergency Visits',
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      maxLines: 1,
                    ),
                    AppText(
                      emergencyOn ? 'Accepting ASAP' : 'Scheduled only',
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ),
            if (isDoctor) ...[
              const SizedBox(width: Space.sm),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(Radii.card),
                  onTap: () => context.push('/caregiver/teleconsultations'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.sm + 2,
                      vertical: Space.sm,
                    ),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(Radii.card),
                      border: Border.all(
                        color: teleconsultOn ? c.brand(300) : c.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: teleconsultOn
                                    ? c.brand(50)
                                    : c.surfaceMuted,
                                borderRadius: BorderRadius.circular(Radii.sm),
                              ),
                              child: Icon(
                                LucideIcons.video,
                                size: 14,
                                color: teleconsultOn
                                    ? c.brand(700)
                                    : c.textMuted,
                              ),
                            ),
                            const Spacer(),
                            SizedBox(
                              height: 28,
                              child: Transform.scale(
                                scale: 0.78,
                                alignment: Alignment.centerRight,
                                child: Switch.adaptive(
                                  value: teleconsultOn,
                                  activeTrackColor: c.brand(700),
                                  onChanged:
                                      (_togglingTeleconsult || !isApproved)
                                          ? null
                                          : _setTeleconsult,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const AppText(
                          'Teleconsultation',
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          maxLines: 1,
                        ),
                        AppText(
                          teleconsultOn ? 'Available · View' : 'Tap to manage',
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// RTL-aware horizontal slider pill with tap fallback for going active/offline.
class CaregiverSlideToToggle extends StatefulWidget {
  const CaregiverSlideToToggle({
    super.key,
    required this.active,
    this.loading = false,
    required this.disabled,
    required this.lockedOffline,
    required this.activateLabel,
    required this.deactivateLabel,
    required this.onToggle,
  });

  final bool active;
  final bool loading;
  final bool disabled;
  final bool lockedOffline;
  final String activateLabel;
  final String deactivateLabel;
  final ValueChanged<bool> onToggle;

  @override
  State<CaregiverSlideToToggle> createState() => _CaregiverSlideToToggleState();
}

class _CaregiverSlideToToggleState extends State<CaregiverSlideToToggle> {
  double _dragOffset = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    const height = 40.0;
    const knobSize = 32.0;
    const pad = 4.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxTravel = (constraints.maxWidth - knobSize - pad * 2)
            .clamp(40.0, double.infinity);
        final restPos = widget.active ? maxTravel : 0.0;
        final visualPos = (restPos + _dragOffset).clamp(0.0, maxTravel);

        return Semantics(
          toggled: widget.active,
          enabled: !widget.disabled,
          label: widget.active ? widget.deactivateLabel : widget.activateLabel,
          child: GestureDetector(
            onTap: widget.disabled ? null : () => widget.onToggle(!widget.active),
            onHorizontalDragUpdate: widget.disabled
                ? null
                : (details) {
                    final delta = isRtl ? -details.delta.dx : details.delta.dx;
                    setState(() {
                      _dragOffset =
                          (_dragOffset + delta).clamp(-maxTravel, maxTravel);
                    });
                  },
            onHorizontalDragEnd: widget.disabled
                ? null
                : (_) {
                    final ratio = visualPos / maxTravel;
                    final next = ratio > 0.5;
                    setState(() => _dragOffset = 0);
                    if (next != widget.active) {
                      widget.onToggle(next);
                    }
                  },
            onHorizontalDragCancel: () => setState(() => _dragOffset = 0),
            child: Opacity(
              opacity: widget.disabled ? 0.65 : 1,
              child: Container(
                height: height,
                decoration: BoxDecoration(
                  color: widget.active ? c.brand(700) : c.surfaceMuted,
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(
                    color: widget.active ? c.brand(700) : c.border,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 44),
                      child: AppText(
                        widget.active
                            ? widget.deactivateLabel
                            : widget.activateLabel,
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: widget.active ? Colors.white : c.text,
                        maxLines: 1,
                        align: TextAlign.center,
                      ),
                    ),
                    AnimatedPositionedDirectional(
                      duration: _dragOffset == 0
                          ? const Duration(milliseconds: 180)
                          : Duration.zero,
                      curve: Curves.easeOutCubic,
                      start: pad + visualPos,
                      top: (height - knobSize) / 2,
                      child: Container(
                        width: knobSize,
                        height: knobSize,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: widget.loading
                            ? Padding(
                                padding: const EdgeInsets.all(10),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: c.brand(700),
                                ),
                              )
                            : Icon(
                                widget.lockedOffline
                                    ? LucideIcons.lock
                                    : widget.active
                                        ? (isRtl
                                            ? LucideIcons.chevronRight
                                            : LucideIcons.chevronLeft)
                                        : (isRtl
                                            ? LucideIcons.chevronLeft
                                            : LucideIcons.chevronRight),
                                size: 16,
                                color: c.brand(700),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Interactive Radar Map + Incoming Broadcast Requests for Caregivers.
class CaregiverLiveRadarPanel extends ConsumerStatefulWidget {
  const CaregiverLiveRadarPanel({super.key, this.showTitle = true});

  final bool showTitle;

  @override
  ConsumerState<CaregiverLiveRadarPanel> createState() =>
      _CaregiverLiveRadarPanelState();
}

class _CaregiverLiveRadarPanelState
    extends ConsumerState<CaregiverLiveRadarPanel> {
  final Set<String> _dismissedIds = {};
  String? _selectedId;
  Timer? _tick;
  StreamSubscription<RealtimeEvent>? _rtSub;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _rtSub = ref.read(realtimeServiceProvider).events.listen((ev) {
        if (!mounted) return;
        if (ev.event.startsWith('care_request.') ||
            ev.event.startsWith('care_offer.')) {
          ref.invalidate(caregiverRadarProvider);
        }
      });
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _rtSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final async = ref.watch(caregiverRadarProvider);

    return async.when(
      loading: () => const Column(
        children: [
          Skeleton(height: 190),
          SizedBox(height: Space.md),
          Skeleton(height: 110),
        ],
      ),
      error: (err, _) => ErrorView(
        error: err,
        onRetry: () => ref.invalidate(caregiverRadarProvider),
      ),
      data: (radar) {
        final nowUtc = ServerClock.nowUtc();
        final visible = radar.items.where((req) {
          if (_dismissedIds.contains(req.id)) return false;
          final exp = DateTime.tryParse(req.expiresAt)?.toUtc();
          if (exp != null && !exp.isAfter(nowUtc)) return false;
          return true;
        }).toList(growable: false);

        if (!radar.online) {
          return const SizedBox.shrink();
        }

        final cgLat = radar.caregiverLat;
        final cgLng = radar.caregiverLng;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showTitle) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AppText(
                    t('p4Caregiver.radar.radarTitle', {
                      'count': '${visible.length}',
                    }),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.bold,
                    color: c.textMuted,
                  ),
                  AppText(
                    t('p4Caregiver.radar.closestFirst'),
                    variant: TypeVariant.caption,
                    color: c.textSubtle,
                  ),
                ],
              ),
              const SizedBox(height: Space.sm),
            ],
            if (cgLat != null && cgLng != null) ...[
              _CaregiverRadarMap(
                caregiverLat: cgLat,
                caregiverLng: cgLng,
                youLabel: t('p4Caregiver.radar.youOnline'),
                pins: visible,
                selectedId: _selectedId,
                onSelectPin: (id) => setState(() => _selectedId = id),
                recenterLabel: t('p4Caregiver.radar.recenter'),
                countLabel: t('p4Caregiver.radar.requestsNearYou', {
                  'count': '${visible.length}',
                }),
              ),
              const SizedBox(height: Space.md),
            ],
            if (visible.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.lg,
                  vertical: Space.xl,
                ),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(Radii.card),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: [
                    Icon(LucideIcons.radar, size: 28, color: c.textMuted),
                    const SizedBox(height: Space.sm),
                    AppText(
                      t('p4Caregiver.radar.emptyNearbyTitle'),
                      weight: AppFontWeight.bold,
                      align: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    AppText(
                      t('p4Caregiver.radar.emptyNearbyText'),
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                      align: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              for (var i = 0; i < visible.length; i++) ...[
                if (i > 0) const SizedBox(height: Space.sm),
                _RadarRequestCard(
                  req: visible[i],
                  selected: _selectedId == visible[i].id,
                  onSelect: () => setState(() => _selectedId = visible[i].id),
                  onDismiss: () =>
                      setState(() => _dismissedIds.add(visible[i].id)),
                ),
              ],
          ],
        );
      },
    );
  }
}

class _CaregiverRadarMap extends StatefulWidget {
  const _CaregiverRadarMap({
    required this.caregiverLat,
    required this.caregiverLng,
    required this.youLabel,
    required this.pins,
    required this.selectedId,
    required this.onSelectPin,
    required this.recenterLabel,
    required this.countLabel,
  });

  final double caregiverLat;
  final double caregiverLng;
  final String youLabel;
  final List<CaregiverRadarRequest> pins;
  final String? selectedId;
  final ValueChanged<String> onSelectPin;
  final String recenterLabel;
  final String countLabel;

  @override
  State<_CaregiverRadarMap> createState() => _CaregiverRadarMapState();
}

class _CaregiverRadarMapState extends State<_CaregiverRadarMap> {
  final _mapCtrl = MapController();

  void _recenter() {
    try {
      _mapCtrl.move(ll.LatLng(widget.caregiverLat, widget.caregiverLng), 12.8);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final center = ll.LatLng(widget.caregiverLat, widget.caregiverLng);
    final urlTemplate = c.isDark
        ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png'
        : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.card),
      child: Container(
        height: 220,
        decoration: BoxDecoration(
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapCtrl,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 12.8,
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
                      radius: 5000,
                      useRadiusInMeter: true,
                      color: c.brand(600).withValues(alpha: 0.08),
                      borderColor: c.brand(600).withValues(alpha: 0.45),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: center,
                      width: 110,
                      height: 44,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.text,
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Text(
                              widget.youLabel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: c.brand(700),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final req in widget.pins)
                      Marker(
                        point: ll.LatLng(req.lat, req.lng),
                        width: 96,
                        height: 44,
                        child: GestureDetector(
                          onTap: () => widget.onSelectPin(req.id),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius:
                                      BorderRadius.circular(Radii.pill),
                                  border: Border.all(
                                    color: widget.selectedId == req.id
                                        ? c.brand(700)
                                        : c.border,
                                    width:
                                        widget.selectedId == req.id ? 2 : 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.14),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                                child: Text(
                                  _formatPkr(req.offeredRate),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: c.brand(800),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: req.isUrgent
                                      ? c.accent(600)
                                      : c.brand(500),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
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
                  widget.countLabel,
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                ),
              ),
            ),
            Positioned.directional(
              textDirection: Directionality.of(context),
              top: 10,
              end: 10,
              child: InkWell(
                onTap: _recenter,
                borderRadius: BorderRadius.circular(Radii.pill),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.crosshair, size: 13, color: c.text),
                      const SizedBox(width: 4),
                      AppText(
                        widget.recenterLabel,
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RadarRequestCard extends ConsumerStatefulWidget {
  const _RadarRequestCard({
    required this.req,
    required this.selected,
    required this.onSelect,
    required this.onDismiss,
  });

  final CaregiverRadarRequest req;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onDismiss;

  @override
  ConsumerState<_RadarRequestCard> createState() => _RadarRequestCardState();
}

class _RadarRequestCardState extends ConsumerState<_RadarRequestCard> {
  bool _sending = false;
  bool _withdrawing = false;

  Future<void> _sendOffer(int offeredRate, {String? note}) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(caregiverApiProvider).submitCareOffer(
            widget.req.id,
            offeredRate: offeredRate,
            note: note,
          );
      if (!mounted) return;
      ref.invalidate(caregiverRadarProvider);
      AppToast.show(
        context,
        ref.read(translateProvider)('p4Caregiver.radar.offerSent'),
      );
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _withdraw() async {
    if (_withdrawing) return;
    setState(() => _withdrawing = true);
    try {
      await ref.read(caregiverApiProvider).withdrawCareOffer(widget.req.id);
      if (!mounted) return;
      ref.invalidate(caregiverRadarProvider);
      AppToast.show(
        context,
        ref.read(translateProvider)('p4Caregiver.radar.offerWithdrawn'),
      );
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
  }

  Future<void> _openCounterSheet(int minAllowed, int maxAllowed) async {
    final res = await showModalBottomSheet<({int ratePaisa, String? note})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => _CounterOfferSheet(
        req: widget.req,
        minAllowed: minAllowed,
        maxAllowed: maxAllowed,
      ),
    );
    if (res == null || !mounted) return;
    await _sendOffer(res.ratePaisa, note: res.note);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final req = widget.req;

    final minAllowed = req.minRatePerVisit ?? 1000;
    final maxAllowed = req.maxRatePerVisit ?? 50000000;
    final canDirectAccept =
        req.offeredRate >= minAllowed && req.offeredRate <= maxAllowed;

    final offer = req.myOffer;
    final offerExp = offer == null
        ? null
        : DateTime.tryParse(offer.expiresAt)?.toUtc();
    final hasPendingOffer = offer != null &&
        offer.status == 'PENDING' &&
        (offerExp == null || offerExp.isAfter(ServerClock.nowUtc()));
    final wasDeclined = offer != null &&
        (offer.status == 'REJECTED' || offer.status == 'DECLINED');

    final km = (req.distanceMeters / 1000).toStringAsFixed(1);
    final start12 = (req.timeWindowStart ?? '').isNotEmpty
        ? formatTime12(req.timeWindowStart!)
        : '';
    final when = req.isUrgent
        ? t('p4Caregiver.radar.nowLabel')
        : req.bookingType == 'RECURRING'
            ? '${req.visitCount}x · ${start12.isNotEmpty ? start12 : req.scheduledDate}'
            : [req.scheduledDate, start12].where((e) => e.isNotEmpty).join(' · ');
    final subParts = [
      if ((req.notes ?? '').trim().isNotEmpty) req.notes!.trim(),
      '$km km',
      if (req.addressPreview.isNotEmpty) req.addressPreview,
      when,
    ].join(' · ');

    final countdown = _countdownLabel(req.expiresAt);
    final initials = req.patientFirstName.isEmpty
        ? 'P'
        : req.patientFirstName.substring(0, 1).toUpperCase();

    return GestureDetector(
      onTap: widget.onSelect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(
            color: widget.selected ? c.brand(700) : c.border,
            width: widget.selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: req.isUrgent ? c.brand(700) : c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: AppText(
                    initials,
                    variant: TypeVariant.body,
                    weight: AppFontWeight.extrabold,
                    color: req.isUrgent ? Colors.white : c.brand(800),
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
                          AppText(
                            '${req.patientFirstName} · ${_specialtyLabel(t, req.specialty)}',
                            weight: AppFontWeight.bold,
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: req.isUrgent
                                  ? c.feedback('danger50')
                                  : req.bookingType == 'RECURRING'
                                      ? c.brand(50)
                                      : c.feedback('success50'),
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: AppText(
                              req.isUrgent
                                  ? t('p4Caregiver.radar.urgentTag')
                                  : req.bookingType == 'RECURRING'
                                      ? t('p4Caregiver.radar.regularTag')
                                      : t('p4Caregiver.radar.scheduledTag'),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: req.isUrgent
                                  ? c.feedback('danger700')
                                  : req.bookingType == 'RECURRING'
                                      ? c.brand(700)
                                      : c.feedback('success700'),
                            ),
                          ),
                          if (countdown.isNotEmpty)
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
                                countdown,
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: c.accent(700),
                                numeric: true,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      AppText(
                        subParts,
                        variant: TypeVariant.caption,
                        color: c.textMuted,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AppText(
                      _formatPkr(req.offeredRate),
                      weight: AppFontWeight.extrabold,
                      numeric: true,
                    ),
                    AppText(
                      req.visitCount > 1
                          ? '/ visit · ${req.visitCount}x'
                          : t('p4Caregiver.radar.offeredFee'),
                      variant: TypeVariant.caption,
                      color: c.textSubtle,
                    ),
                  ],
                ),
              ],
            ),
            if (hasPendingOffer) ...[
              const SizedBox(height: Space.sm + 2),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.md,
                  vertical: Space.sm,
                ),
                decoration: BoxDecoration(
                  color: c.feedback('success50'),
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(color: c.feedback('success200')),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: AppText(
                        t('p4Caregiver.radar.waitingCustomer', {
                          'amount': _formatPkr(offer.offeredRate),
                        }),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.semibold,
                        color: c.feedback('success700'),
                      ),
                    ),
                    TextButton(
                      onPressed: _withdrawing ? null : _withdraw,
                      child: AppText(
                        t('p4Caregiver.radar.withdraw'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: c.feedback('danger700'),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              if (wasDeclined) ...[
                const SizedBox(height: Space.sm),
                Container(
                  padding: const EdgeInsets.all(Space.sm),
                  decoration: BoxDecoration(
                    color: c.accent(50),
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                  child: AppText(
                    t('p4Caregiver.radar.offerDeclinedNotice'),
                    variant: TypeVariant.caption,
                    color: c.accent(700),
                  ),
                ),
              ],
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: t('p4Caregiver.radar.decline'),
                      variant: ButtonVariant.secondary,
                      onPressed: _sending ? null : widget.onDismiss,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      label: canDirectAccept
                          ? 'Accept ${_formatPkr(req.offeredRate)}'
                          : 'Offer Counter',
                      loading: _sending,
                      onPressed: _sending
                          ? null
                          : () {
                              if (canDirectAccept) {
                                _sendOffer(req.offeredRate);
                              } else {
                                _openCounterSheet(minAllowed, maxAllowed);
                              }
                            },
                    ),
                  ),
                ],
              ),
              if (canDirectAccept) ...[
                const SizedBox(height: Space.xs),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _sending
                        ? null
                        : () => _openCounterSheet(minAllowed, maxAllowed),
                    icon: const Icon(LucideIcons.pencil, size: 14),
                    label: const Text('Send Custom Offer'),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _CounterOfferSheet extends ConsumerStatefulWidget {
  const _CounterOfferSheet({
    required this.req,
    required this.minAllowed,
    required this.maxAllowed,
  });

  final CaregiverRadarRequest req;
  final int minAllowed;
  final int maxAllowed;

  @override
  ConsumerState<_CounterOfferSheet> createState() => _CounterOfferSheetState();
}

class _CounterOfferSheetState extends ConsumerState<_CounterOfferSheet> {
  late final TextEditingController _rateCtrl;
  late final TextEditingController _noteCtrl;

  @override
  void initState() {
    super.initState();
    final initial = widget.req.myOffer?.offeredRate ??
        (widget.req.offeredRate >= widget.minAllowed
            ? widget.req.offeredRate
            : widget.minAllowed);
    _rateCtrl =
        TextEditingController(text: (initial / 100).round().toString());
    _noteCtrl =
        TextEditingController(text: widget.req.myOffer?.note ?? '');
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final parsedRupees = int.tryParse(_rateCtrl.text.trim());
    final parsedPaisa = parsedRupees == null ? null : parsedRupees * 100;
    final isValid = parsedPaisa != null &&
        parsedPaisa >= widget.minAllowed &&
        parsedPaisa <= widget.maxAllowed;

    final chips = <int>{
      for (final bump in const [20000, 50000, 100000])
        (widget.req.offeredRate + bump)
            .clamp(widget.minAllowed, widget.maxAllowed),
    }.toList()
      ..sort();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.md,
          Space.lg,
          MediaQuery.of(context).viewInsets.bottom + Space.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppText(
              t('p4Caregiver.radar.counterSheetTitle', {
                'name': widget.req.patientFirstName,
              }),
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
            ),
            const SizedBox(height: Space.xs),
            AppText(
              t('p4Caregiver.radar.bracketHint', {
                'min': _formatPkr(widget.minAllowed),
                'max': _formatPkr(widget.maxAllowed),
              }),
              variant: TypeVariant.caption,
              color: c.textMuted,
            ),
            const SizedBox(height: Space.md),
            if (chips.isNotEmpty) ...[
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  for (final candidate in chips)
                    ChoiceChip(
                      label: Text(_formatPkr(candidate)),
                      selected: parsedPaisa == candidate,
                      onSelected: (_) => setState(() {
                        _rateCtrl.text = (candidate / 100).round().toString();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: Space.md),
            ],
            AppTextField(
              label: t('p4Caregiver.radar.yourOfferLabel'),
              controller: _rateCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
            ),
            if (!isValid) ...[
              const SizedBox(height: 4),
              AppText(
                t('p4Caregiver.radar.bracketHint', {
                  'min': _formatPkr(widget.minAllowed),
                  'max': _formatPkr(widget.maxAllowed),
                }),
                variant: TypeVariant.caption,
                color: c.feedback('danger700'),
              ),
            ],
            const SizedBox(height: Space.md),
            AppTextField(
              label: t('p4Caregiver.radar.noteLabel'),
              hint: t('p4Caregiver.radar.notePlaceholder'),
              controller: _noteCtrl,
              maxLines: 2,
            ),
            const SizedBox(height: Space.lg),
            AppButton(
              label: t('p4Caregiver.radar.sendOffer'),
              icon: LucideIcons.send,
              block: true,
              onPressed: !isValid
                  ? null
                  : () => Navigator.of(context).pop((
                        ratePaisa: parsedPaisa,
                        note: _noteCtrl.text.trim().isEmpty
                            ? null
                            : _noteCtrl.text.trim(),
                      )),
            ),
          ],
        ),
      ),
    );
  }
}
