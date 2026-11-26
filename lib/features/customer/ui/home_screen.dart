import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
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
import '../domain/booking.dart';
import '../domain/customer_enums.dart';
import '../domain/visit.dart';

/// Distinct but all drawn from the Care theme scales: soft surfaces with a
/// semantic icon so the chips stay readable in light and dark mode.
const _services = [
  (
    specialty: Specialty.doctor,
    labelKey: 'mobileCustomer.home.serviceDoctor',
    icon: LucideIcons.heartPulse,
    tone: 'brand',
  ),
  (
    specialty: Specialty.nursing,
    labelKey: 'mobileCustomer.home.serviceNursing',
    icon: LucideIcons.stethoscope,
    tone: 'primary',
  ),
  (
    specialty: Specialty.physiotherapy,
    labelKey: 'mobileCustomer.home.servicePhysio',
    icon: LucideIcons.activity,
    tone: 'info',
  ),
  (
    specialty: Specialty.postSurgeryCare,
    labelKey: 'mobileCustomer.home.servicePostOp',
    icon: LucideIcons.heartHandshake,
    tone: 'warning',
  ),
  (
    specialty: Specialty.elderlyCare,
    labelKey: 'mobileCustomer.home.serviceElderly',
    icon: LucideIcons.accessibility,
    tone: 'success',
  ),
];

Color _serviceTileBg(CareColors c, String tone) => switch (tone) {
      'info' => c.feedback('info50'),
      'warning' => c.liveSoft,
      'success' => c.feedback('success50'),
      'brand' => c.brand(100),
      _ => c.primarySoft,
    };

Color _serviceTileFg(CareColors c, String tone) => switch (tone) {
      'info' => c.feedback('info600'),
      'warning' => c.accent(600),
      'success' => c.feedback('success600'),
      'brand' => c.brand(600),
      _ => c.primaryText,
    };


String _period() {
  final h = DateTime.now().hour;
  return h < 12 ? 'morning' : h < 17 ? 'afternoon' : 'evening';
}

/// Customer home: greeting hero, a floating search shortcut, emergency, service
/// grid, and upcoming visits. Structure from RN `HomeScreen`.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final unread = ref.watch(customerUnreadCountProvider).value ?? 0;

    return RefreshIndicator(
      color: c.brand(700),
      onRefresh: () async {
        ref.invalidate(customerBookingsProvider);
        ref.invalidate(customerUnreadCountProvider);
        await ref.read(customerBookingsProvider.future).catchError((_) => <CustomerBookingListItem>[]);
      },
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          HomeHeader(
            name: me?.fullName.trim() ?? '',
            greeting: t('customerA.home.greeting', {'period': _period()}),
            subtitle: t('customerA.home.subtitle'),
            unreadCount: unread,
            topPadding: MediaQuery.of(context).padding.top,
            notificationRoute: '/customer/notifications',
          ),
          Padding(
              padding:
                  const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ActiveVisitBanner(t: t),
                  _QuickCareCard(
                    t: t,
                    onRightNow: (sp) =>
                        context.push('/customer/emergency', extra: sp),
                    onSchedule: (sp) {
                      ref
                          .read(customerSpecialtyFilterProvider.notifier)
                          .select(sp);
                      ref.read(customerTabProvider.notifier).select(1);
                    },
                  ),
                  _OnboardPatientCard(t: t),
                  const SizedBox(height: Space.lg),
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
    );
  }
}

/// Top-of-home action card asking what service the customer needs and whether
/// they want urgent care right now or a scheduled visit.
class _QuickCareCard extends StatefulWidget {
  const _QuickCareCard({
    required this.t,
    required this.onRightNow,
    required this.onSchedule,
  });

  final Translate t;
  final ValueChanged<Specialty?> onRightNow;
  final ValueChanged<Specialty?> onSchedule;

  @override
  State<_QuickCareCard> createState() => _QuickCareCardState();
}

class _QuickCareCardState extends State<_QuickCareCard> {
  Specialty? _selected;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = widget.t;

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.22 : 0.04),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(
            t('p4Customer.home.quickCare.title'),
            variant: TypeVariant.h2,
            weight: AppFontWeight.extrabold,
          ),
          const SizedBox(height: 4),
          AppText(
            t('p4Customer.home.quickCare.subtitle'),
            variant: TypeVariant.small,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final s in _services)
                _QuickServiceChip(
                  icon: s.icon,
                  label: t(s.labelKey),
                  bg: _serviceTileBg(c, s.tone),
                  fg: _serviceTileFg(c, s.tone),
                  selected: _selected == s.specialty,
                  onTap: () => setState(() {
                    _selected = _selected == s.specialty ? null : s.specialty;
                  }),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
          AppText(
            t('p4Customer.home.quickCare.whenLabel'),
            variant: TypeVariant.caption,
            weight: AppFontWeight.bold,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Expanded(
                child: _QuickActionTile(
                  icon: LucideIcons.siren,
                  title: t('p4Customer.home.quickCare.rightNow'),
                  subtitle: t('p4Customer.home.quickCare.rightNowSub'),
                  backgroundColor: c.danger,
                  onTap: () => widget.onRightNow(_selected),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _QuickActionTile(
                  icon: LucideIcons.calendarClock,
                  title: t('p4Customer.home.quickCare.schedule'),
                  subtitle: t('p4Customer.home.quickCare.scheduleSub'),
                  backgroundColor: CareColors.brandFixed(700),
                  onTap: () => widget.onSchedule(_selected),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickServiceChip extends StatelessWidget {
  const _QuickServiceChip({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final selectedFg = c.isDark ? c.brand(950) : Colors.white;
    return PressScale(
      onTap: onTap,
      scale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? c.brand(700) : bg,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(
            color: selected ? c.brand(700) : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: selected ? selectedFg : fg),
            const SizedBox(width: 6),
            AppText(
              label,
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
              color: selected ? selectedFg : c.text,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.backgroundColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color backgroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 14),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(icon, color: Colors.white, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    title,
                    variant: TypeVariant.body,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  AppText(
                    subtitle,
                    variant: TypeVariant.caption,
                    color: Colors.white.withValues(alpha: 0.88),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(t('p4Lists.home.activeTrack'),
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.bold,
                          color: Colors.white),
                      const SizedBox(width: 3),
                      const Icon(LucideIcons.arrowRight,
                          size: 13, color: Colors.white),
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

/// A first-run onboarding card inviting the customer to add a patient. Shown
/// only when the patient list has loaded and is empty.
class _OnboardPatientCard extends ConsumerWidget {
  const _OnboardPatientCard({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patients = ref.watch(customerPatientsProvider).value;
    if (patients == null || patients.isNotEmpty) {
      return const SizedBox.shrink();
    }
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: PressScale(
        onTap: () => context.push('/customer/patient-form'),
        scale: 0.99,
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: c.brand(50),
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: c.brand(100)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                    color: c.brand(700),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child: const Icon(LucideIcons.userPlus,
                    color: Colors.white, size: 24),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(t('p4Lists.home.onboardTitle'),
                        weight: AppFontWeight.bold, maxLines: 1),
                    const SizedBox(height: 2),
                    AppText(t('p4Lists.home.onboardText'),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 2),
                    const SizedBox(height: Space.sm),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(t('p4Lists.home.onboardCta'),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            color: c.brand(700)),
                        const SizedBox(width: 4),
                        Icon(LucideIcons.arrowRight,
                            size: 15, color: c.brand(700)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}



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
