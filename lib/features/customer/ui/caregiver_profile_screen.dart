import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/shadows.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/caregiver_directory.dart';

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
                      _Header(t: t, cg: cg, name: name),
                      const SizedBox(height: Space.xl),
                      _StatRow(t: t, cg: cg),
                      const SizedBox(height: Space.xl),
                      if ((cg.bio ?? '').isNotEmpty) ...[
                        SectionHeader(
                            title: t('p4Customer.caregiverProfile.about')),
                        AppText(cg.bio!, color: c.textMuted),
                        const SizedBox(height: Space.xl),
                      ],
                      _LicenseCard(
                          t: t,
                          licenseBody: profile.licenseBody,
                          licenseNumber: profile.licenseNumber),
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
          IconButton(
            onPressed: () {},
            icon: Icon(LucideIcons.heart, color: c.text),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.t, required this.cg, required this.name});
  final Translate t;
  final CaregiverSearchItem cg;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final initials =
        name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0]).join().toUpperCase();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 96,
          height: 112,
          decoration: BoxDecoration(
            color: c.brand(100),
            borderRadius: BorderRadius.circular(Radii.lg),
            image: cg.photoUrl != null
                ? DecorationImage(image: NetworkImage(cg.photoUrl!), fit: BoxFit.cover)
                : null,
            boxShadow: Shadows.card(dark: c.isDark),
          ),
          alignment: Alignment.center,
          child: cg.photoUrl == null
              ? AppText(initials,
                  variant: TypeVariant.h1,
                  weight: AppFontWeight.extrabold,
                  color: c.brand(800))
              : null,
        ),
        const SizedBox(width: Space.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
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
                  AppText(t('p4Customer.caregiverProfile.perVisit'),
                      variant: TypeVariant.small, color: c.textMuted),
                ],
              ),
            ],
          ),
        ),
      ],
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
        value: t('p4Customer.caregiverProfile.experienceValue',
            {'n': cg.experienceYears ?? 0}),
        label: t('p4Customer.caregiverProfile.experience')
      ),
      (value: '${cg.ratingCount}', label: t('p4Customer.caregiverProfile.reviews')),
      (value: cg.ratingAverage, label: t('p4Customer.caregiverProfile.rating')),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
        boxShadow: Shadows.card(dark: c.isDark),
      ),
      child: Row(
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) Container(width: 1, height: 32, color: c.border),
            Expanded(
              child: Column(
                children: [
                  AppText(stats[i].value,
                      variant: TypeVariant.title,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700)),
                  const SizedBox(height: 2),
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
