import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/shadows.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/logo.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/theme_toggle.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/state/auth_controller.dart';
import '../data/customer_providers.dart';
import '../domain/booking.dart';
import '../domain/customer_enums.dart';
import '../domain/visit.dart';

const _services = [
  (specialty: 'NURSING', labelKey: 'p4Customer.home.services.nursing', icon: LucideIcons.stethoscope),
  (specialty: 'PHYSIOTHERAPY', labelKey: 'p4Customer.home.services.physiotherapy', icon: LucideIcons.activity),
  (specialty: 'POST_SURGERY_CARE', labelKey: 'p4Customer.home.services.postSurgery', icon: LucideIcons.heartHandshake),
  (specialty: 'ELDERLY_CARE', labelKey: 'p4Customer.home.services.elderly', icon: LucideIcons.accessibility),
  (specialty: 'DOCTOR', labelKey: 'p4Lists.home.serviceDoctor', icon: LucideIcons.heartPulse),
];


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
          _TopArea(
            name: me?.fullName.trim() ?? '',
            greeting: t('customerA.home.greeting', {'period': _period()}),
            subtitle: t('customerA.home.subtitle'),
            unread: unread,
            topPad: MediaQuery.of(context).padding.top,
          ),
          Padding(
              padding:
                  const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ActiveVisitBanner(t: t),
                  _SearchCard(
                    title: t('mobileCustomer.home.searchTitle'),
                    hint: t('mobileCustomer.home.searchHint'),
                    onTap: () {
                      ref
                          .read(customerSpecialtyFilterProvider.notifier)
                          .select(null);
                      ref.read(customerTabProvider.notifier).select(1);
                    },
                  ),
                  const SizedBox(height: Space.md),
                  _EmergencyCard(
                    title: t('mobileCustomer.emergency.title'),
                    hint: t('mobileCustomer.emergency.homeHint'),
                  ),
                  _OnboardPatientCard(t: t),
                  const SizedBox(height: Space.xl),
                  SectionHeader(title: t('mobileCustomer.home.servicesTitle')),
                  _ServiceGrid(
                    t: t,
                    onTap: (spWire) {
                      final sp = Specialty.from(spWire);
                      ref
                          .read(customerSpecialtyFilterProvider.notifier)
                          .select(sp);
                      ref.read(customerTabProvider.notifier).select(1);
                    },
                  ),
                  const SizedBox(height: Space.xl),
                  SectionHeader(
                    title: t('p4Customer.home.upcomingTitle'),
                    action: TextButton(
                      onPressed: () =>
                          ref.read(customerTabProvider.notifier).select(2),
                      child: AppText(t('p4Customer.home.seeAll'),
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: c.brand(700)),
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

/// Branded mint header: logo row, greeting and name — mirrors the caregiver
/// Today screen so both roles share one visual language.
class _TopArea extends ConsumerWidget {
  const _TopArea({
    required this.name,
    required this.greeting,
    required this.subtitle,
    required this.unread,
    required this.topPad,
  });
  final String name;
  final String greeting;
  final String subtitle;
  final int unread;
  final double topPad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      child: Container(
        width: double.infinity,
        color: c.brand(50),
        child: Stack(
          children: [
            Positioned(right: -40, top: -50, child: _blob(c.brand(100), 170)),
            Positioned(
              right: 40,
              bottom: -70,
              child: _blob(c.brand(100).withValues(alpha: 0.7), 140),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  Space.lg, topPad + Space.md, Space.lg, Space.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const LogoMark(size: 34, variant: LogoVariant.onLight),
                      const SizedBox(width: Space.sm),
                      const Wordmark(size: 21),
                      const Spacer(),
                      const ThemeToggle(size: 22),
                      const SizedBox(width: Space.sm),
                      const LangToggle(),
                      const SizedBox(width: Space.sm),
                      _BellButton(count: unread),
                      const SizedBox(width: Space.sm + 2),
                      PressScale(
                        onTap: () =>
                            ref.read(customerTabProvider.notifier).select(4),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: c.brand(600), width: 1.8),
                            boxShadow: [
                              BoxShadow(
                                color: c.shadow.withValues(alpha: 0.08),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: Avatar(
                            name: name.isNotEmpty ? name : 'User',
                            size: 38,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xl),
                  AppText('$greeting,',
                      variant: TypeVariant.title,
                      weight: AppFontWeight.regular,
                      color: c.text,
                      maxLines: 1),
                  if (name.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    AppText(name,
                        variant: TypeVariant.h1,
                        weight: AppFontWeight.extrabold,
                        color: c.text,
                        maxLines: 1),
                  ],
                  const SizedBox(height: Space.sm),
                  AppText(subtitle,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob(Color color, double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

class _BellButton extends StatelessWidget {
  const _BellButton({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: () => context.push('/customer/notifications'),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(LucideIcons.bell, color: context.care.text, size: 23),
          if (count > 0)
            Positioned(
              right: -5,
              top: -5,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                    color: CareColors.accentFixed(400),
                    shape: BoxShape.circle,
                    border: Border.all(color: context.care.brand(50), width: 2)),
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                child: Center(
                  child: Text(count > 9 ? '9+' : '$count',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          fontFamily: kFontFamily)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchCard extends StatelessWidget {
  const _SearchCard(
      {required this.title, required this.hint, required this.onTap});
  final String title;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          boxShadow: Shadows.pop(dark: c.isDark),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                  color: CareColors.brandFixed(700), borderRadius: BorderRadius.circular(Radii.md)),
              child: const Icon(LucideIcons.search, color: Colors.white, size: 24),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(title, weight: AppFontWeight.bold, maxLines: 1),
                  AppText(hint,
                      variant: TypeVariant.small, color: c.textMuted, maxLines: 1),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, color: c.brand(600)),
          ],
        ),
      ),
    );
  }
}

class _EmergencyCard extends StatelessWidget {
  const _EmergencyCard({required this.title, required this.hint});
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: () => context.push('/customer/emergency'),
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.dangerSoft,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: c.feedback('danger200')),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  color: c.danger, borderRadius: BorderRadius.circular(Radii.md)),
              child: const Icon(LucideIcons.siren,
                  color: Colors.white, size: 22),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(title,
                      weight: AppFontWeight.bold,
                      color: c.feedback('danger700'),
                      maxLines: 1),
                  AppText(hint,
                      variant: TypeVariant.small,
                      color: c.danger,
                      maxLines: 1),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, color: c.danger),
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
    for (final item in bookings) {
      for (final v in item.visits) {
        if (_active.contains(v.status)) {
          live = v;
          break;
        }
      }
      if (live != null) break;
    }
    if (live == null) return const SizedBox.shrink();
    final v = live;
    final enRoute = v.status == 'EN_ROUTE';
    final c = context.care;

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: PressScale(
        onTap: () => context.push('/customer/visit/${v.id}'),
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

const _serviceColors = [
  (bg: Color(0xFFEFF6FF), fg: Color(0xFF2563EB)), // Nursing (Blue)
  (bg: Color(0xFFF3E8FF), fg: Color(0xFF7E22CE)), // Physio (Purple)
  (bg: Color(0xFFFFF1F2), fg: Color(0xFFE11D48)), // Post Surgery (Rose)
  (bg: Color(0xFFECFDF5), fg: Color(0xFF059669)), // Elderly (Emerald)
  (bg: Color(0xFFFFFBEB), fg: Color(0xFFD97706)), // Doctor (Amber)
];

class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({required this.t, required this.onTap});
  final Translate t;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    // Compact rows rather than tall half-empty boxes: a service is a label,
    // not a poster, and the old 2-column grid left the odd tile stranded.
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < _services.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            PressScale(
              onTap: () => onTap(_services[i].specialty),
              scale: 0.995,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: Space.md, vertical: Space.sm + 2),
                child: Row(
                  children: [
                    _ServiceTile(
                      icon: _services[i].icon,
                      bg: _serviceColors[i % _serviceColors.length].bg,
                      fg: _serviceColors[i % _serviceColors.length].fg,
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: AppText(t(_services[i].labelKey),
                          variant: TypeVariant.body,
                          weight: AppFontWeight.bold,
                          maxLines: 1),
                    ),
                    Icon(LucideIcons.chevronRight,
                        size: 18, color: c.textSubtle),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.icon,
    required this.bg,
    required this.fg,
  });
  final IconData icon;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isDark = c.isDark;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: isDark ? bg.withValues(alpha: 0.18) : bg,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Icon(icon, color: fg, size: 24),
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
      onTap: () => context.push('/customer/visit/${v.id}'),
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
                  AppText('${v.timeWindowStart}–${v.timeWindowEnd}',
                      variant: TypeVariant.small, color: c.textMuted, maxLines: 1),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: confirmed ? c.feedback('success50') : c.accent(50),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: AppText(
                        confirmed
                            ? t('p4Customer.home.status.confirmed')
                            : t('p4Customer.home.status.requested'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: confirmed ? c.feedback('success700') : c.accent(700)),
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
