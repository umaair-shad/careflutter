import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/home_header.dart';
import '../../../shared/widgets/states.dart';
import '../../auth/state/auth_controller.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/booking.dart';
import '../domain/customer_enums.dart';
import '../domain/visit.dart';
import '../domain/visit_location.dart';
import 'customer_live_radar.dart';

/// Customer home: simple, post-login only.
/// Greeting + one primary CTA + active visit status + active live request.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _timeGreeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final unread = ref.watch(customerUnreadCountProvider).value ?? 0;
    final activeRequest = ref.watch(customerActiveRequestProvider).value;
    final user = ref.watch(authControllerProvider).me;
    final addresses =
        ref.watch(customerAddressesProvider).value ?? const <Address>[];
    final firstName = (user?.fullName ?? '').trim().split(' ').first;
    final primaryAddr = addresses.isNotEmpty ? addresses.first : null;
    final locationSubtitle = primaryAddr != null
        ? [
            if ((primaryAddr.label ?? '').trim().isNotEmpty)
              primaryAddr.label!.trim(),
            if (primaryAddr.city.trim().isNotEmpty) primaryAddr.city.trim(),
          ].join(' · ')
        : 'Verified home care at your doorstep';

    return ColoredBox(
      color: c.headerBg,
      child: SafeArea(
        bottom: false,
        child: ColoredBox(
          color: c.bg,
          child: RefreshIndicator(
            color: c.brand(700),
            onRefresh: () async {
              ref.invalidate(customerBookingsProvider);
              ref.invalidate(customerActiveRequestProvider);
              ref.invalidate(customerBookingGuardProvider);
              ref.invalidate(customerAddressesProvider);
              ref.invalidate(customerPatientsProvider);
              ref.invalidate(customerUnreadCountProvider);
              await Future.wait([
                ref.read(authControllerProvider.notifier).reloadMe(),
                ref
                    .read(customerBookingsProvider.future)
                    .catchError((_) => <CustomerBookingListItem>[]),
              ]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                HomeHeader(
                  name: firstName,
                  greeting: _timeGreeting(),
                  subtitle: locationSubtitle,
                  unreadCount: unread,
                  topPadding: 0,
                  notificationRoute: '/customer/notifications',
                ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.lg, Space.lg, Space.lg, Space.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ActiveVisitBanner(t: t),
                if (activeRequest != null) ...[
                  CustomerLiveRadarSection(showComposerWhenIdle: false),
                  const SizedBox(height: Space.lg),
                ],
                _PrimaryRequestCta(t: t),
                const SizedBox(height: Space.lg),
                _SpecialtyQuickRow(t: t),
                const SizedBox(height: Space.xl),
                SectionHeader(
                  title: t('p4Customer.home.upcomingTitle'),
                  bottomPadding: 4,
                  action: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: InkWell(
                      onTap: () =>
                          ref.read(customerTabProvider.notifier).select(2),
                      child: AppText(t('p4Customer.home.seeAll'),
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: c.brand(700)),
                    ),
                  ),
                ),
                _UpcomingVisits(t: t),
              ],
            ),
          ),
        ],
      ),
          ),
        ),
      ),
    );
  }
}

class _PrimaryRequestCta extends StatelessWidget {
  const _PrimaryRequestCta({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CareColors.brandFixed(800),
            CareColors.brandFixed(700),
          ],
        ),
        borderRadius: BorderRadius.circular(Radii.xl),
        boxShadow: [
          BoxShadow(
            color: c.brand(900).withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.2)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.shieldCheck,
                        size: 12, color: CareColors.brandFixed(200)),
                    const SizedBox(width: 5),
                    AppText(
                      'PMDC & PNC Verified',
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          AppText(
            t('p4Customer.home.quickCare.title'),
            variant: TypeVariant.h2,
            weight: AppFontWeight.extrabold,
            color: Colors.white,
          ),
          const SizedBox(height: 4),
          AppText(
            'Find the nearest available caregiver starting from 500 m.',
            variant: TypeVariant.small,
            color: CareColors.brandFixed(100),
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: PressScale(
                  onTap: () => context.push('/customer/emergency'),
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.radio,
                            size: 16, color: CareColors.brandFixed(800)),
                        const SizedBox(width: 8),
                        Flexible(
                          child: AppText(
                            t.has('p4Customer.home.requestCareCta')
                                ? t('p4Customer.home.requestCareCta')
                                : t('p4Customer.home.quickCare.ctaSchedule'),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.extrabold,
                            color: CareColors.brandFixed(900),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                flex: 2,
                child: PressScale(
                  onTap: () => context.push('/customer/teleconsults'),
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(Radii.md),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(LucideIcons.video,
                            size: 15, color: Colors.white),
                        const SizedBox(width: 6),
                        const Flexible(
                          child: AppText(
                            'Video',
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            color: Colors.white,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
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

class _SpecialtyQuickRow extends ConsumerWidget {
  const _SpecialtyQuickRow({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final items = [
      (
        spec: Specialty.doctor,
        label: t('p4Lists.findCare.filterDoctor'),
        icon: LucideIcons.stethoscope,
      ),
      (
        spec: Specialty.nursing,
        label: t('p4Customer.findCare.filters.nursing'),
        icon: LucideIcons.heartPulse,
      ),
      (
        spec: Specialty.physiotherapy,
        label: t('p4Customer.findCare.filters.physiotherapy'),
        icon: LucideIcons.activity,
      ),
      (
        spec: Specialty.postSurgeryCare,
        label: t('p4Customer.findCare.filters.postSurgery'),
        icon: LucideIcons.shieldCheck,
      ),
      (
        spec: Specialty.elderlyCare,
        label: t('p4Customer.findCare.filters.elderly'),
        icon: LucideIcons.heartHandshake,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(
          'Browse by specialty',
          variant: TypeVariant.small,
          weight: AppFontWeight.extrabold,
          color: c.text,
        ),
        const SizedBox(height: Space.sm),
        SizedBox(
          height: 88,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
            itemBuilder: (context, index) {
              final item = items[index];
              return PressScale(
                onTap: () {
                  ref
                      .read(customerSpecialtyFilterProvider.notifier)
                      .select(item.spec);
                  ref.read(customerTabProvider.notifier).select(1);
                },
                child: SizedBox(
                  width: 78,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: c.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.border),
                        ),
                        child: Icon(item.icon, size: 22, color: c.brand(700)),
                      ),
                      const SizedBox(height: 6),
                      AppText(
                        item.label,
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: c.text,
                        align: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// A tappable banner shown when the customer has a live visit (caregiver
/// en route or on-site), linking straight to that visit. Hidden otherwise.
class _ActiveVisitBanner extends ConsumerWidget {
  const _ActiveVisitBanner({required this.t});
  final Translate t;

  static const _active = {'EN_ROUTE', 'CHECKED_IN', 'IN_PROGRESS'};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(customerBookingsProvider).value;
    if (bookings == null) return const SizedBox.shrink();
    Visit? live;
    String? liveBookingId;
    for (final item in bookings) {
      for (final v in item.visits) {
        if (_active.contains(v.status)) {
          live = v;
          liveBookingId = item.booking.id;
          break;
        }
      }
      if (live != null) break;
    }
    if (live == null || liveBookingId == null) return const SizedBox.shrink();
    final v = live;
    final enRoute = v.status == 'EN_ROUTE';
    final c = context.care;

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: PressScale(
        onTap: () => context.push('/customer/booking/$liveBookingId'),
        scale: 0.99,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.lg),
          child: Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: CareColors.brandFixed(700),
              boxShadow: [
                BoxShadow(
                    color: c.brand(900).withValues(alpha: 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 7)),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      shape: BoxShape.circle),
                  child: const Icon(LucideIcons.navigation,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                                color: Colors.white, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          AppText(t('p4Lists.home.activeTitle'),
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: CareColors.brandFixed(100)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      AppText(
                          enRoute
                              ? t('p4Lists.home.activeEnRoute')
                              : t('p4Lists.home.activeInProgress'),
                          weight: AppFontWeight.bold,
                          color: Colors.white,
                          // Two lines: "Your caregiver is on the way" does not
                          // fit on one beside the track pill.
                          maxLines: 2),
                    ],
                  ),
                ),
                _LiveEtaPill(
                  visitId: v.id,
                  enRoute: enRoute,
                  fallbackLabel: t('p4Lists.home.activeTrack'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Live ETA pill inside the Home "Your caregiver is on the way" banner.
/// Seeds from `GET /customer/visits/:id/location` and updates in real time on
/// `visit.location` socket events, falling back to `Track →` until a fix arrives.
class _LiveEtaPill extends ConsumerStatefulWidget {
  const _LiveEtaPill({
    required this.visitId,
    required this.enRoute,
    required this.fallbackLabel,
  });

  final String visitId;
  final bool enRoute;
  final String fallbackLabel;

  @override
  ConsumerState<_LiveEtaPill> createState() => _LiveEtaPillState();
}

class _LiveEtaPillState extends ConsumerState<_LiveEtaPill> {
  static final Map<String, VisitLocationFix> _cache = {};
  VisitLocationFix? _fix;
  bool _seeded = false;
  StreamSubscription<RealtimeEvent>? _sub;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _fix = _cache[widget.visitId];
    if (_fix != null) _seeded = true;
    if (widget.enRoute) {
      _seed();
      _sub = ref.read(realtimeServiceProvider).events.listen(_onEvent);
      _poll = Timer.periodic(const Duration(seconds: 10), (_) => _seed());
    }
  }

  @override
  void didUpdateWidget(covariant _LiveEtaPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visitId != widget.visitId ||
        oldWidget.enRoute != widget.enRoute) {
      _poll?.cancel();
      _poll = null;
      _sub?.cancel();
      _sub = null;
      _fix = _cache[widget.visitId];
      _seeded = _fix != null;
      if (widget.enRoute) {
        _seed();
        _sub = ref.read(realtimeServiceProvider).events.listen(_onEvent);
        _poll = Timer.periodic(const Duration(seconds: 10), (_) => _seed());
      }
    }
  }

  Future<void> _seed() async {
    try {
      final fix =
          await ref.read(customerApiProvider).getVisitLocation(widget.visitId);
      if (!mounted) return;
      final changed = fix != null &&
          (_fix == null ||
              fix.at.isAfter(_fix!.at) ||
              fix.etaMinutes != _fix!.etaMinutes ||
              fix.lat != _fix!.lat);
      if (changed) {
        _cache[widget.visitId] = fix;
        setState(() {
          _fix = fix;
          _seeded = true;
        });
      } else if (!_seeded) {
        setState(() => _seeded = true);
      }
    } catch (_) {
      if (mounted && !_seeded) setState(() => _seeded = true);
    }
  }

  void _onEvent(RealtimeEvent e) {
    if (e.event != 'visit.location') return;
    final data = e.data;
    if (data is! Map || data['visitId'] != widget.visitId) return;
    final fix = VisitLocationFix.fromJson(Map<String, dynamic>.from(data));
    _cache[widget.visitId] = fix;
    if (mounted) {
      setState(() {
        _fix = fix;
        _seeded = true;
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eta = widget.enRoute ? _fix?.etaMinutes : null;
    final hasEta = eta != null;
    if (widget.enRoute && !_seeded && !hasEta) {
      return const SizedBox(width: 68, height: 28);
    }
    final String label;
    if (!hasEta) {
      label = widget.fallbackLabel;
    } else if (eta <= 0) {
      label = 'Arriving now';
    } else {
      final dur = formatEtaDuration(eta);
      label = (_fix?.estimate ?? false) ? '~$dur' : dur;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasEta) ...[
            const Icon(LucideIcons.clock, size: 13, color: Colors.white),
            const SizedBox(width: 4),
          ],
          AppText(
            label,
            variant: TypeVariant.caption,
            weight: AppFontWeight.bold,
            color: Colors.white,
          ),
          if (!hasEta) ...[
            const SizedBox(width: 3),
            const Icon(LucideIcons.arrowRight, size: 13, color: Colors.white),
          ],
        ],
      ),
    );
  }
}

/// A first-run onboarding card inviting the customer to add a patient. Shown
/// only when the patient list has loaded and is empty.
class _UpcomingVisits extends ConsumerWidget {
  const _UpcomingVisits({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final async = ref.watch(customerBookingsProvider);
    return async.when(
      loading: () => Column(
        children: [
          Skeleton(height: 84),
          const SizedBox(height: Space.sm),
          Skeleton(height: 84),
        ],
      ),
      error: (e, _) =>
          ErrorView(error: e, onRetry: () => ref.invalidate(customerBookingsProvider)),
      data: (bookings) {
        final now = DateTime.now();
        final rows = <({Visit v, Booking b})>[];
        for (final item in bookings) {
          for (final v in item.visits) {
            final isUpcoming =
                (v.status == 'CONFIRMED' || v.status == 'REQUESTED');
            final date = DateTime.tryParse(v.scheduledDate);
            if (isUpcoming && (date == null || date.isAfter(now.subtract(const Duration(days: 1))))) {
              rows.add((v: v, b: item.booking));
            }
          }
        }
        rows.sort((a, b) => a.v.scheduledDate.compareTo(b.v.scheduledDate));
        final upcoming = rows.take(4).toList();

        if (upcoming.isEmpty) {
          return Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: c.border),
            ),
            child: EmptyView(
              icon: LucideIcons.calendarCheck,
              title: t('mobileCustomer.home.upcomingEmpty'),
              text: t('mobileCustomer.home.upcomingEmptyText'),
            ),
          );
        }
        return Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < upcoming.length; i++) ...[
                if (i > 0) Divider(height: 1, color: c.border, indent: Space.lg, endIndent: Space.lg),
                _VisitRow(t: t, v: upcoming[i].v, b: upcoming[i].b),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _VisitRow extends StatelessWidget {
  const _VisitRow({required this.t, required this.v, required this.b});
  final Translate t;
  final Visit v;
  final Booking b;

  String _dayLabel(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const months = [
      'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  String _service(String s) => switch (s) {
        'NURSING' => t('p4Customer.home.service.nursing'),
        'PHYSIOTHERAPY' => t('p4Customer.home.service.physiotherapy'),
        'POST_SURGERY_CARE' => t('p4Customer.home.service.postSurgery'),
        'ELDERLY_CARE' => t('p4Customer.home.service.elderly'),
        'DOCTOR' => t.has('p4Customer.home.service.doctor')
            ? t('p4Customer.home.service.doctor')
            : (t('p4Customer.home.services.nursing') == 'نرسنگ'
                ? 'ڈاکٹر سے مشورہ'
                : 'Doctor Consultation'),
        _ => s,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final confirmed = v.status == 'CONFIRMED';
    return PressScale(
      onTap: () => context.push('/customer/booking/${b.id}'),
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 56,
              decoration: BoxDecoration(
                  color: c.brand(50), borderRadius: BorderRadius.circular(Radii.md)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppText(_dayLabel(v.scheduledDate).split(' ').first,
                      variant: TypeVariant.h2,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(800)),
                  AppText(_dayLabel(v.scheduledDate).split(' ').last,
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.semibold,
                      color: c.brand(600)),
                ],
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(_service(b.serviceType),
                      weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(formatTimeRange12(v.timeWindowStart, v.timeWindowEnd),
                      variant: TypeVariant.small, color: c.textMuted, maxLines: 1),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: c.surfaceMuted,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: AppText(
                        confirmed
                            ? t('p4Customer.home.status.confirmed')
                            : t('p4Customer.home.status.requested'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: c.textMuted),
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}
