import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/avatar_photo_editor.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/booking.dart';
import '../domain/caregiver_directory.dart';
import '../domain/visit.dart';

final caregiverProfileProvider = FutureProvider.autoDispose
    .family<PublicCaregiver, String>((ref, id) {
  return ref.watch(customerApiProvider).getCaregiver(id);
});

String specialtyLabel(Translate t, String s) => switch (s) {
      'NURSING' => t('p4Customer.caregiverProfile.role.nurse'),
      'PHYSIOTHERAPY' => t('p4Customer.caregiverProfile.role.physiotherapist'),
      'POST_SURGERY_CARE' => t('p4Customer.caregiverProfile.role.postSurgery'),
      'ELDERLY_CARE' => t('p4Customer.caregiverProfile.role.elderly'),
      'DOCTOR' => t('p4Customer.caregiverProfile.role.doctor'),
      _ => s,
    };

/// Caregiver detail — photo, stats, about, verified license, and a pinned Book
/// CTA. Layout inspired by the shared "doctor details" reference, in the
/// CareSaath palette.
class CaregiverProfileScreen extends ConsumerWidget {
  const CaregiverProfileScreen({super.key, required this.caregiverId, this.onBook});
  final String caregiverId;
  final void Function(CaregiverSearchItem caregiver)? onBook;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverProfileProvider(caregiverId));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.isDark ? kLightStatusBar : kDarkStatusBar,
      child: Scaffold(
      backgroundColor: c.bg,
      body: async.when(
        loading: () => const Center(child: _ProfileSkeleton()),
        error: (e, _) => SafeArea(
          child: Column(
            children: [
              _TopBar(t: t),
              Expanded(
                  child: ErrorView(
                      error: e,
                      onRetry: () =>
                          ref.invalidate(caregiverProfileProvider(caregiverId)))),
            ],
          ),
        ),
        data: (profile) {
          final cg = profile.caregiver;
          final name = cg.user.fullName.isEmpty
              ? t('p4Customer.caregiverProfile.caregiverFallback')
              : cg.user.fullName;
          return SafeArea(
            bottom: false,
            child: Column(
              children: [
                _TopBar(t: t),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                        Space.lg, Space.sm, Space.lg, Space.xxl),
                    children: [
                      _Header(
                          t: t,
                          cg: cg,
                          name: name,
                          verified: profile.licenseBody.isNotEmpty ||
                              profile.licenseNumber.isNotEmpty),
                      const SizedBox(height: Space.xl),
                      _StatRow(t: t, cg: cg),
                      const SizedBox(height: Space.xl),
                      if ((cg.bio ?? '').isNotEmpty) ...[
                        SectionHeader(
                            title: t('p4Customer.caregiverProfile.about')),
                        AppText(cg.bio!, color: c.textMuted),
                        const SizedBox(height: Space.xl),
                      ],
                      if (cg.serviceArea.cities.isNotEmpty) ...[
                        SectionHeader(
                            title: t(
                                'p4Lists.caregiverProfile.serviceAreasTitle')),
                        Wrap(
                          spacing: Space.sm,
                          runSpacing: Space.sm,
                          children: [
                            for (final city in cg.serviceArea.cities)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: Space.md, vertical: 7),
                                decoration: BoxDecoration(
                                  color: c.brand(50),
                                  borderRadius:
                                      BorderRadius.circular(Radii.md),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.mapPin,
                                        size: 13, color: c.brand(700)),
                                    const SizedBox(width: 5),
                                    AppText(city,
                                        variant: TypeVariant.small,
                                        weight: AppFontWeight.semibold,
                                        color: c.brand(700)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: Space.xl),
                      ],
                      _LicenseCard(
                          t: t,
                          licenseBody: profile.licenseBody,
                          licenseNumber: profile.licenseNumber),
                      if (profile.availabilityRules.isNotEmpty) ...[
                        const SizedBox(height: Space.xl),
                        SectionHeader(
                            title: t('p4Lists.caregiverProfile.availabilityTitle')),
                        _AvailabilityCard(
                            t: t, rules: profile.availabilityRules),
                      ],
                      const SizedBox(height: Space.xl),
                      _RecentVisits(t: t, caregiverId: caregiverId),
                    ],
                  ),
                ),
                _BookBar(t: t, cg: cg, onBook: onBook),
              ],
            ),
          );
        },
      ),
    ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.t});
  final Translate t;
  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(LucideIcons.arrowLeft, color: c.text),
          ),
          const Spacer(),
          AppText(t('p4Customer.caregiverProfile.topbar'),
              weight: AppFontWeight.bold),
          const Spacer(),
          // Balances the back button so the title stays centered.
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(
      {required this.t,
      required this.cg,
      required this.name,
      required this.verified});
  final Translate t;
  final CaregiverSearchItem cg;
  final String name;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 96,
              height: 112,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: c.border),
                boxShadow: [
                  BoxShadow(
                    color: c.shadow.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: GestureDetector(
                onTap: (cg.photoUrl ?? '').isEmpty
                    ? null
                    : () => openAvatarViewer(context,
                        photoUrl: cg.photoUrl!, name: name),
                child: Avatar(
                  name: name,
                  photoUrl: cg.photoUrl,
                  size: 96,
                  height: 112,
                  radius: BorderRadius.circular(Radii.card),
                  initialsVariant: TypeVariant.h1,
                ),
              ),
            ),
            if (verified)
              Positioned(
                bottom: -6,
                right: -6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Icon(
                    LucideIcons.badgeCheck,
                    size: 20,
                    color: c.brand(600),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: Space.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: c.brand(50), borderRadius: BorderRadius.circular(999)),
                child: AppText(specialtyLabel(t, cg.specialty),
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: c.brand(700)),
              ),
              const SizedBox(height: Space.sm),
              AppText(name,
                  variant: TypeVariant.h1,
                  weight: AppFontWeight.extrabold,
                  maxLines: 2),
              const SizedBox(height: Space.xs),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppText('Rs ${(cg.ratePerVisit / 100).round()}',
                      variant: TypeVariant.title,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: AppText(t('p4Customer.caregiverProfile.perVisit'),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 1),
                  ),
                ],
              ),
              if (verified || cg.badge != null) ...[
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: 6,
                  children: [
                    if (verified)
                      _ProfileBadge(
                        icon: LucideIcons.shieldCheck,
                        label: t('p4Lists.caregiverProfile.verified'),
                        bg: c.feedback('success50'),
                        fg: c.feedback('success700'),
                      ),
                    if (cg.badge != null)
                      _tierBadge(context, t, cg.badge!),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  _ProfileBadge _tierBadge(BuildContext context, Translate t, String badge) {
    final c = context.care;
    final (bg, fg) = switch (badge) {
      'PLATINUM' => (c.feedback('info50'), c.feedback('info700')),
      'GOLD' => (c.accent(50), c.accent(700)),
      'SILVER' => (c.surfaceMuted, c.textMuted),
      _ => (c.brand(50), c.brand(700)),
    };
    return _ProfileBadge(
      icon: LucideIcons.medal,
      label: t('labels.caregiverBadge.$badge'),
      bg: bg,
      fg: fg,
    );
  }
}

/// A small pill used in the profile header (verified / tier).
class _ProfileBadge extends StatelessWidget {
  const _ProfileBadge({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
  });
  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          AppText(label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: fg),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.t, required this.cg});
  final Translate t;
  final CaregiverSearchItem cg;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final stats = [
      (
        icon: LucideIcons.award,
        value: t('p4Customer.caregiverProfile.experienceValue',
            {'n': cg.experienceYears ?? 0}),
        label: t('p4Customer.caregiverProfile.experience'),
        iconColor: c.brand(700),
      ),
      (
        icon: LucideIcons.messageSquare,
        value: '${cg.ratingCount}',
        label: t('p4Customer.caregiverProfile.reviews'),
        iconColor: c.brand(700),
      ),
      (
        icon: LucideIcons.star,
        value: cg.ratingAverage,
        label: t('p4Customer.caregiverProfile.rating'),
        iconColor: CareColors.accentFixed(500),
      ),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.md + 2, horizontal: Space.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) Container(width: 1, height: 40, color: c.border),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                    child: Icon(stats[i].icon,
                        size: 17, color: stats[i].iconColor),
                  ),
                  const SizedBox(height: Space.xs),
                  AppText(stats[i].value,
                      variant: TypeVariant.body,
                      weight: AppFontWeight.extrabold,
                      color: c.text),
                  const SizedBox(height: 1),
                  AppText(stats[i].label,
                      variant: TypeVariant.caption, color: c.textMuted),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LicenseCard extends StatelessWidget {
  const _LicenseCard(
      {required this.t,
      required this.licenseBody,
      required this.licenseNumber});
  final Translate t;
  final String licenseBody;
  final String licenseNumber;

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
          Icon(LucideIcons.badgeCheck, color: c.brand(700), size: 28),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(
                    t('p4Customer.caregiverProfile.verified',
                        {'body': licenseBody}),
                    weight: AppFontWeight.bold, color: c.brand(800)),
                if (licenseNumber.isNotEmpty)
                  AppText(
                      t('p4Customer.caregiverProfile.license',
                          {'number': licenseNumber}),
                      variant: TypeVariant.small, color: c.brand(700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Weekly availability windows grouped by day (0 = Sun … 6 = Sat).
class _AvailabilityCard extends StatelessWidget {
  const _AvailabilityCard({required this.t, required this.rules});
  final Translate t;
  final List<AvailabilityWindow> rules;

  static const _dayKeys = ['sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat'];

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final byDay = <int, List<AvailabilityWindow>>{};
    for (final r in rules) {
      (byDay[r.dayOfWeek] ??= []).add(r);
    }
    final days = byDay.keys.toList()..sort();
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: Space.lg, vertical: Space.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0) Divider(height: 1, color: c.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.sm + 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.sm),
                    ),
                    child: AppText(
                        t('p4Lists.caregiverProfile.days.${_dayKeys[days[i]]}'),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: c.brand(700)),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Wrap(
                      spacing: Space.sm,
                      runSpacing: 4,
                      children: [
                        for (final w in byDay[days[i]]!)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.clock,
                                  size: 13, color: c.textMuted),
                              const SizedBox(width: 4),
                              AppText('${w.startTime}–${w.endTime}',
                                  variant: TypeVariant.small,
                                  weight: AppFontWeight.semibold),
                            ],
                          ),
                      ],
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
}

/// Recent visits the customer has had with this caregiver, derived from the
/// existing bookings provider (matched on `caregiverId`). Hidden when none.
class _RecentVisits extends ConsumerWidget {
  const _RecentVisits({required this.t, required this.caregiverId});
  final Translate t;
  final String caregiverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final bookings = ref.watch(customerBookingsProvider).value;
    if (bookings == null) return const SizedBox.shrink();

    final rows = <({Visit v, Booking b})>[];
    for (final item in bookings) {
      if (item.booking.caregiverId != caregiverId) continue;
      for (final v in item.visits) {
        rows.add((v: v, b: item.booking));
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    rows.sort((a, b) => b.v.scheduledDate.compareTo(a.v.scheduledDate));
    final recent = rows.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
            title: t('p4Lists.caregiverProfile.recentVisitsTitle')),
        Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < recent.length; i++) ...[
                if (i > 0)
                  Divider(
                      height: 1,
                      color: c.border,
                      indent: Space.lg,
                      endIndent: Space.lg),
                _RecentVisitRow(t: t, v: recent[i].v),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentVisitRow extends StatelessWidget {
  const _RecentVisitRow({required this.t, required this.v});
  final Translate t;
  final Visit v;

  ({Color bg, Color fg, String label}) _status(BuildContext ctx) {
    final c = ctx.care;
    switch (v.status) {
      case 'COMPLETED':
      case 'CHECKED_OUT':
        return (
          bg: c.feedback('success50'),
          fg: c.feedback('success700'),
          label: t('p4Lists.caregiverProfile.visitStatus.completed')
        );
      case 'EN_ROUTE':
        return (
          bg: c.accent(50),
          fg: c.accent(700),
          label: t('p4Lists.caregiverProfile.visitStatus.active')
        );
      case 'CHECKED_IN':
      case 'IN_PROGRESS':
        return (
          bg: c.brand(50),
          fg: c.brand(700),
          label: t('p4Lists.caregiverProfile.visitStatus.active')
        );
      case 'CANCELLED':
      case 'DECLINED':
        return (
          bg: c.dangerSoft,
          fg: c.feedback('danger700'),
          label: t('p4Lists.caregiverProfile.visitStatus.cancelled')
        );
      default:
        return (
          bg: c.surfaceMuted,
          fg: c.textMuted,
          label: t('p4Lists.caregiverProfile.visitStatus.upcoming')
        );
    }
  }

  String _date(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${m[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final st = _status(context);
    return PressScale(
      onTap: () => context.push('/customer/visit/${v.id}'),
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md)),
              child: Icon(LucideIcons.calendarCheck,
                  size: 19, color: c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(_date(v.scheduledDate),
                      weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 1),
                  AppText(formatTimeRange12(v.timeWindowStart, v.timeWindowEnd),
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                  color: st.bg, borderRadius: BorderRadius.circular(999)),
              child: AppText(st.label,
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: st.fg),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookBar extends StatelessWidget {
  const _BookBar({required this.t, required this.cg, required this.onBook});
  final Translate t;
  final CaregiverSearchItem cg;
  final void Function(CaregiverSearchItem)? onBook;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: AppButton(
            label: t('p4Customer.caregiverProfile.book'),
            icon: LucideIcons.calendarDays,
            block: true,
            onPressed: onBook == null ? null : () => onBook!(cg),
          ),
        ),
      ),
    );
  }
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: const [
          SizedBox(height: 40),
          Skeleton(height: 112),
          SizedBox(height: Space.xl),
          Skeleton(height: 72),
          SizedBox(height: Space.xl),
          Skeleton(height: 120),
        ],
      ),
    );
  }
}
