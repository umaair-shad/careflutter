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
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/avatar_photo_editor.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/booking.dart';
import '../domain/caregiver_directory.dart';
import '../domain/teleconsultation.dart';
import '../domain/visit.dart';
import 'teleconsult_booking_sheet.dart';

final caregiverProfileProvider = FutureProvider.autoDispose
    .family<PublicCaregiver, String>((ref, id) {
  return ref.watch(customerApiProvider).getCaregiver(id);
});

final _teleconsultDoctorsProvider =
    FutureProvider.autoDispose<List<TeleconsultDoctor>>((ref) async {
  try {
    return await ref.watch(customerApiProvider).listTeleconsultDoctors();
  } catch (_) {
    return const [];
  }
});

final _myTeleconsultsProvider =
    FutureProvider.autoDispose<List<TeleconsultationSummary>>((ref) async {
  try {
    return await ref.watch(customerApiProvider).listMyTeleconsultations();
  } catch (_) {
    return const [];
  }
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
                  child: RefreshIndicator(
                    color: c.brand(700),
                    onRefresh: () async {
                      ref.invalidate(caregiverProfileProvider(caregiverId));
                      await ref
                          .read(caregiverProfileProvider(caregiverId).future)
                          .catchError((_) => profile);
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                          Space.lg, Space.sm, Space.lg, Space.xxl),
                      children: [
                        // 1. Hero Profile + Key Stats Card
                        _HeroProfileCard(
                          t: t,
                          cg: cg,
                          name: name,
                          verified: profile.licenseBody.isNotEmpty ||
                              profile.licenseNumber.isNotEmpty,
                          licenseBody: profile.licenseBody,
                          availableNow: profile.availableNow,
                        ),
                        if (cg.onActiveVisit) ...[
                          const SizedBox(height: Space.md),
                          Container(
                            padding: const EdgeInsets.all(Space.md),
                            decoration: BoxDecoration(
                              color: c.accent(50),
                              borderRadius: BorderRadius.circular(Radii.card),
                              border: Border.all(color: c.accent(200)),
                            ),
                            child: Row(
                              children: [
                                Icon(LucideIcons.clock,
                                    size: 16, color: c.accent(700)),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: AppText(
                                    t('p4Customer.caregiverProfile.onActiveVisitNotice'),
                                    variant: TypeVariant.caption,
                                    weight: AppFontWeight.semibold,
                                    color: c.accent(700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: Space.lg),
                        // 2. About Section
                        if ((cg.bio ?? '').isNotEmpty) ...[
                          _CategoryCard(
                            icon: LucideIcons.userCheck,
                            title: t('p4Customer.caregiverProfile.about'),
                            child: AppText(cg.bio!, color: c.textMuted),
                          ),
                          const SizedBox(height: Space.md),
                        ],
                        // 3. Whole-city coverage + rate range + upcoming busy slots
                        if (cg.serviceArea.cities.isNotEmpty) ...[
                          _CategoryCard(
                            icon: LucideIcons.mapPin,
                            title: t('p4Lists.caregiverProfile.serviceAreasTitle'),
                            child: _CityCoverageCard(
                              cities: cg.serviceArea.cities,
                              minRate: cg.minRatePerVisit ?? cg.ratePerVisit,
                              maxRate: cg.maxRatePerVisit ?? cg.ratePerVisit,
                            ),
                          ),
                          const SizedBox(height: Space.md),
                        ],
                        if (profile.busySlots.isNotEmpty) ...[
                          _CategoryCard(
                            icon: LucideIcons.calendarClock,
                            title: t('p4Customer.caregiverProfile.busySlotsTitle'),
                            child: _BusySlotsCard(slots: profile.busySlots),
                          ),
                          const SizedBox(height: Space.md),
                        ],
                        // 4. Video Teleconsultation card (doctors only)
                        if (cg.specialty == 'DOCTOR') ...[
                          _TeleconsultDoctorCard(doctorId: caregiverId),
                          const SizedBox(height: Space.md),
                        ],
                        // 5. Your Past Visits & Teleconsultations with this Caregiver
                        _RecentVisits(
                          t: t,
                          caregiverId: caregiverId,
                          isDoctor: cg.specialty == 'DOCTOR',
                        ),
                      ],
                    ),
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

/// Unified elevated hero card combining avatar, name (Role), tier badge,
/// and 2-row key stats (experience, reviews, rating + visit fee, range, city).
class _HeroProfileCard extends StatelessWidget {
  const _HeroProfileCard({
    required this.t,
    required this.cg,
    required this.name,
    required this.verified,
    required this.licenseBody,
    required this.availableNow,
  });

  final Translate t;
  final CaregiverSearchItem cg;
  final String name;
  final bool verified;
  final String licenseBody;
  final bool availableNow;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.24 : 0.045),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            t: t,
            cg: cg,
            name: name,
            verified: verified,
            availableNow: availableNow,
          ),
          const SizedBox(height: Space.lg),
          Divider(height: 1, color: c.border),
          const SizedBox(height: Space.md),
          _StatGrid(t: t, cg: cg, licenseBody: licenseBody),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.2 : 0.035),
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
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 15, color: c.brand(700)),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppText(
                  title,
                  variant: TypeVariant.body,
                  weight: AppFontWeight.extrabold,
                  maxLines: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          child,
        ],
      ),
    );
  }
}

class _CityCoverageCard extends ConsumerWidget {
  const _CityCoverageCard({
    required this.cities,
    required this.minRate,
    required this.maxRate,
  });

  final List<String> cities;
  final int minRate;
  final int maxRate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final cityText = cities.join(', ');
    final minRs = (minRate / 100).round();
    final maxRs = (maxRate / 100).round();
    final feeRange =
        minRs == maxRs ? 'PKR $minRs' : 'PKR $minRs – $maxRs';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(LucideIcons.building2, size: 15, color: c.brand(700)),
            const SizedBox(width: 6),
            AppText(
              cityText,
              variant: TypeVariant.body,
              weight: AppFontWeight.bold,
              color: c.text,
            ),
            const SizedBox(width: 6),
            AppText(
              '· ${t('p4Customer.caregiverProfile.allCityBadge')}',
              variant: TypeVariant.small,
              color: c.textMuted,
            ),
          ],
        ),
        const SizedBox(height: Space.xs),
        AppText(
          '${t('p4Customer.caregiverProfile.feeRangeLabel')}: $feeRange',
          variant: TypeVariant.caption,
          weight: AppFontWeight.semibold,
          color: c.brand(700),
        ),
      ],
    );
  }
}

class _BusySlotsCard extends StatelessWidget {
  const _BusySlotsCard({required this.slots});
  final List<BusySlot> slots;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Wrap(
      spacing: Space.xs,
      runSpacing: Space.xs,
      children: [
        for (final s in slots.take(8))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: c.surfaceMuted,
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(color: c.border),
            ),
            child: AppText(
              '${s.date} · ${formatTimeRange12(s.timeWindowStart, s.timeWindowEnd)}',
              variant: TypeVariant.caption,
              weight: AppFontWeight.semibold,
              color: c.textMuted,
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.t,
    required this.cg,
    required this.name,
    required this.verified,
    required this.availableNow,
  });
  final Translate t;
  final CaregiverSearchItem cg;
  final String name;
  final bool verified;
  final bool availableNow;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final role = specialtyLabel(t, cg.specialty);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 78,
          height: 86,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: c.border),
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
              size: 78,
              height: 86,
              radius: BorderRadius.circular(Radii.card),
              initialsVariant: TypeVariant.h2,
            ),
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: name,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: c.text,
                        height: 1.25,
                      ),
                    ),
                    TextSpan(
                      text: ' ($role)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: c.textMuted,
                      ),
                    ),
                  ],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (cg.badge != null || verified || availableNow) ...[
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: Space.xs + 2,
                  runSpacing: 6,
                  children: [
                    if (cg.badge != null) _tierBadge(context, t, cg.badge!),
                    if (verified)
                      _ProfileBadge(
                        icon: LucideIcons.badgeCheck,
                        label: t('p4Lists.caregiverProfile.verified'),
                        bg: c.brand(50),
                        fg: c.brand(700),
                      ),
                    if (availableNow)
                      _ProfileBadge(
                        icon: LucideIcons.circleDot,
                        label: t('p4Customer.emergency.availableNow'),
                        bg: c.feedback('success50'),
                        fg: c.feedback('success700'),
                      ),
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

/// A small pill used in the profile header (tier / live availability).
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

class _StatGrid extends StatelessWidget {
  const _StatGrid({
    required this.t,
    required this.cg,
    required this.licenseBody,
  });
  final Translate t;
  final CaregiverSearchItem cg;
  final String licenseBody;

  String _grouped(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final row1 = [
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

    final rateRs = _grouped((cg.ratePerVisit / 100).round());
    final hasRange = cg.minRatePerVisit != null &&
        cg.maxRatePerVisit != null &&
        cg.minRatePerVisit != cg.maxRatePerVisit;
    final city = cg.serviceArea.cities.isNotEmpty
        ? cg.serviceArea.cities.first
        : 'Lahore';

    final row2 = [
      (
        icon: LucideIcons.banknote,
        value: 'Rs $rateRs',
        label: 'Visit fee',
        iconColor: c.brand(700),
      ),
      if (hasRange)
        (
          icon: LucideIcons.arrowLeftRight,
          value:
              '${_grouped((cg.minRatePerVisit! / 100).round())}–${_grouped((cg.maxRatePerVisit! / 100).round())}',
          label: 'Min–Max (Rs)',
          iconColor: c.brand(700),
        ),
      (
        icon: LucideIcons.mapPin,
        value: city,
        label: 'City',
        iconColor: c.brand(700),
      ),
      if (!hasRange && licenseBody.isNotEmpty)
        (
          icon: LucideIcons.shieldCheck,
          value: licenseBody,
          label: 'Council',
          iconColor: c.brand(700),
        ),
    ];

    Widget buildRow(
      List<({IconData icon, String value, String label, Color iconColor})>
          stats,
    ) {
      return Row(
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) Container(width: 1, height: 32, color: c.border),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(stats[i].icon, size: 14, color: stats[i].iconColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: AppText(
                          stats[i].value,
                          variant: TypeVariant.small,
                          weight: AppFontWeight.extrabold,
                          color: c.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  AppText(
                    stats[i].label,
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      children: [
        buildRow(row1),
        const SizedBox(height: Space.md),
        Divider(height: 1, color: c.border),
        const SizedBox(height: Space.md),
        buildRow(row2),
      ],
    );
  }
}

/// Video teleconsultation card shown on a doctor's profile screen when the
/// doctor has teleconsultation enabled. Opens [TeleconsultBookingSheet].
class _TeleconsultDoctorCard extends ConsumerWidget {
  const _TeleconsultDoctorCard({required this.doctorId});
  final String doctorId;

  String _rupees(int paisa) {
    final r = (paisa / 100).round();
    final s = r.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return 'Rs $buf';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final doctors = ref.watch(_teleconsultDoctorsProvider).asData?.value;
    if (doctors == null) return const SizedBox.shrink();
    TeleconsultDoctor? doc;
    for (final d in doctors) {
      if (d.id == doctorId) {
        doc = d;
        break;
      }
    }
    if (doc == null) return const SizedBox.shrink();
    final target = doc;

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.brand(200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                alignment: Alignment.center,
                child: Icon(LucideIcons.video, size: 19, color: c.brand(700)),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppText('Video teleconsultation',
                            weight: AppFontWeight.bold),
                        if (target.teleconsultAvailableNow) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.feedback('success50'),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: AppText(
                              'Online',
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: c.feedback('success700'),
                            ),
                          ),
                        ],
                      ],
                    ),
                    AppText(
                      '${target.teleconsultDurationMin} min video call · digital prescription',
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                    ),
                  ],
                ),
              ),
              AppText(
                _rupees(target.teleconsultRate),
                variant: TypeVariant.lead,
                weight: AppFontWeight.extrabold,
                color: c.brand(700),
                numeric: true,
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          AppButton(
            label: 'Book video consult',
            icon: LucideIcons.video,
            variant: ButtonVariant.secondary,
            block: true,
            onPressed: () async {
              final ok = await showAppSheet<bool>(
                context: context,
                title: 'Video teleconsultation',
                body: (_) => TeleconsultBookingSheet(doctor: target),
              );
              if (ok == true) {
                ref.invalidate(_myTeleconsultsProvider);
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Recent visits & teleconsultations the customer has had with this caregiver.
class _RecentVisits extends ConsumerWidget {
  const _RecentVisits({
    required this.t,
    required this.caregiverId,
    this.isDoctor = false,
  });
  final Translate t;
  final String caregiverId;
  final bool isDoctor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final bookings = ref.watch(customerBookingsProvider).value;
    final teleconsults = isDoctor
        ? (ref.watch(_myTeleconsultsProvider).asData?.value ?? const [])
            .where((tc) => tc.doctorId == caregiverId)
            .toList()
        : const <TeleconsultationSummary>[];
    if (bookings == null && teleconsults.isEmpty) {
      return const SizedBox.shrink();
    }

    final rows = <({Visit v, Booking b})>[];
    for (final item in bookings ?? const <CustomerBookingListItem>[]) {
      if (item.booking.caregiverId != caregiverId) continue;
      for (final v in item.visits) {
        rows.add((v: v, b: item.booking));
      }
    }
    if (rows.isEmpty && teleconsults.isEmpty) return const SizedBox.shrink();
    rows.sort((a, b) => b.v.scheduledDate.compareTo(a.v.scheduledDate));
    final recentVisits = rows.take(3).toList();
    final recentTc = teleconsults.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: isDoctor
              ? 'Recent visits & teleconsultations'
              : t('p4Lists.caregiverProfile.recentVisitsTitle'),
        ),
        Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < recentVisits.length; i++) ...[
                if (i > 0)
                  Divider(
                      height: 1,
                      color: c.border,
                      indent: Space.lg,
                      endIndent: Space.lg),
                _RecentVisitRow(t: t, v: recentVisits[i].v),
              ],
              for (var i = 0; i < recentTc.length; i++) ...[
                if (recentVisits.isNotEmpty || i > 0)
                  Divider(
                      height: 1,
                      color: c.border,
                      indent: Space.lg,
                      endIndent: Space.lg),
                _RecentTeleconsultRow(tc: recentTc[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentTeleconsultRow extends StatelessWidget {
  const _RecentTeleconsultRow({required this.tc});
  final TeleconsultationSummary tc;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final dt = DateTime.tryParse(tc.scheduledStartAt ?? tc.createdAt)?.toLocal();
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final dateText = dt != null ? '${dt.day} ${m[dt.month - 1]}' : tc.createdAt;
    return InkWell(
      onTap: () => context.push('/customer/teleconsultation/${tc.id}'),
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(LucideIcons.video, size: 19, color: c.brand(700)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(dateText, weight: AppFontWeight.bold, maxLines: 1),
                const SizedBox(height: 1),
                AppText(
                  'Video consult · ${tc.mode == 'INSTANT' ? 'Instant' : 'Scheduled'}',
                  variant: TypeVariant.small,
                  color: c.textMuted,
                  maxLines: 1,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(999),
            ),
            child: AppText(
              tc.status.replaceAll('_', ' '),
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.brand(700),
            ),
          ),
          const SizedBox(width: Space.xs),
          Icon(LucideIcons.chevronRight, size: 16, color: c.textMuted),
        ],
      ),
      ),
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
