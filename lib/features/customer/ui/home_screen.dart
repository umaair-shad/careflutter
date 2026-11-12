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
import '../../../shared/motion/entrance.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/hero_band.dart';
import '../../../shared/widgets/logo.dart';
import '../../../shared/widgets/states.dart';
import '../../auth/state/auth_controller.dart';
import '../data/customer_providers.dart';
import '../domain/booking.dart';
import '../domain/visit.dart';

const _services = [
  (specialty: 'NURSING', nameKey: 'nursing', icon: LucideIcons.stethoscope, tone: _Tone.teal),
  (specialty: 'PHYSIOTHERAPY', nameKey: 'physiotherapy', icon: LucideIcons.activity, tone: _Tone.mint),
  (specialty: 'POST_SURGERY_CARE', nameKey: 'postSurgery', icon: LucideIcons.heartHandshake, tone: _Tone.marigold),
  (specialty: 'ELDERLY_CARE', nameKey: 'elderly', icon: LucideIcons.accessibility, tone: _Tone.sand),
];

enum _Tone { teal, mint, marigold, sand }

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
    final first = me?.fullName.split(' ').first;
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
          HeroBand(
            overlap: 30,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        first != null
                            ? t('customerA.home.greetingNamed',
                                {'period': _period(), 'name': first})
                            : t('customerA.home.greeting', {'period': _period()}),
                        variant: TypeVariant.h2,
                        weight: AppFontWeight.extrabold,
                        color: Colors.white,
                      ),
                      const SizedBox(height: 2),
                      AppText(t('customerA.home.subtitle'),
                          variant: TypeVariant.small,
                          color: CareColors.brandFixed(100),
                          maxLines: 1),
                    ],
                  ),
                ),
                _BellButton(count: unread),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -30),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SearchCard(
                    title: t('mobileCustomer.home.searchTitle'),
                    hint: t('mobileCustomer.home.searchHint'),
                    onTap: () =>
                        ref.read(customerTabProvider.notifier).select(1),
                  ),
                  const SizedBox(height: Space.md),
                  _EmergencyCard(
                    title: t('mobileCustomer.emergency.title'),
                    hint: t('mobileCustomer.emergency.homeHint'),
                  ),
                  const SizedBox(height: Space.xl),
                  SectionHeader(title: t('mobileCustomer.home.servicesTitle')),
                  _ServiceGrid(
                    t: t,
                    onTap: (_) =>
                        ref.read(customerTabProvider.notifier).select(1),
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
          ),
        ],
      ),
    );
  }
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
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                shape: BoxShape.circle),
            child: const Icon(LucideIcons.bell,
                color: Colors.white, size: 22),
          ),
          if (count > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                    color: CareColors.accentFixed(400),
                    shape: BoxShape.circle,
                    border: Border.all(color: CareColors.brandFixed(800), width: 2)),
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
                  color: c.brand(700), borderRadius: BorderRadius.circular(Radii.md)),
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

class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({required this.t, required this.onTap});
  final Translate t;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: Space.md,
      crossAxisSpacing: Space.md,
      childAspectRatio: 1.5,
      children: [
        for (final s in _services)
          PressScale(
            onTap: () => onTap(s.specialty),
            scale: 0.98,
            child: Container(
              padding: const EdgeInsets.all(Space.lg),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(Radii.lg),
                border: Border.all(color: c.border),
                boxShadow: Shadows.card(dark: c.isDark),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _ServiceTile(icon: s.icon, tone: s.tone),
                  AppText(t('p4Customer.home.services.${s.nameKey}'),
                      weight: AppFontWeight.bold, maxLines: 1),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.icon, required this.tone});
  final IconData icon;
  final _Tone tone;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final (bg, fg) = switch (tone) {
      _Tone.teal => (c.brand(50), c.brand(700)),
      _Tone.mint => (c.brand(100), c.brand(800)),
      _Tone.marigold => (c.accent(50), c.accent(600)),
      _Tone.sand => (c.accent(100), c.accent(700)),
    };
    return Container(
      width: 44,
      height: 44,
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.md)),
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
            boxShadow: Shadows.card(dark: c.isDark),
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
