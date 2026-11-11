import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import '../domain/pagination.dart';

const _specialtyLabels = {
  null: 'All',
  Specialty.nursing: 'Nursing',
  Specialty.physiotherapy: 'Physiotherapy',
  Specialty.postSurgeryCare: 'Post-surgery',
  Specialty.elderlyCare: 'Elderly',
};

final _searchProvider = FutureProvider.autoDispose
    .family<Paginated<CaregiverSearchItem>, Specialty?>((ref, specialty) {
  return ref.watch(customerApiProvider).searchCaregivers(specialty: specialty, limit: 30);
});

class FindCareScreen extends ConsumerStatefulWidget {
  const FindCareScreen({super.key});

  @override
  ConsumerState<FindCareScreen> createState() => _FindCareScreenState();
}

class _FindCareScreenState extends ConsumerState<FindCareScreen> {
  Specialty? _specialty;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final async = ref.watch(_searchProvider(_specialty));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.isDark ? kLightStatusBar : kDarkStatusBar,
      child: Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText('Find Care',
                      variant: TypeVariant.h2, weight: AppFontWeight.extrabold),
                  const SizedBox(height: Space.md),
                  _SearchField(),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                children: [
                  for (final entry in _specialtyLabels.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.sm),
                      child: _Chip(
                        label: entry.value,
                        selected: _specialty == entry.key,
                        onTap: () => setState(() => _specialty = entry.key),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: async.when(
                loading: () => ListView(
                  padding: const EdgeInsets.all(Space.lg),
                  children: List.generate(
                      5,
                      (_) => const Padding(
                          padding: EdgeInsets.only(bottom: Space.md),
                          child: Skeleton(height: 96))),
                ),
                error: (e, _) => ErrorView(
                    error: e,
                    onRetry: () => ref.invalidate(_searchProvider(_specialty))),
                data: (page) {
                  final list = page.items;
                  if (list.isEmpty) {
                    return const Center(
                      child: EmptyView(
                        icon: Icons.search_off_rounded,
                        title: 'No caregivers found',
                        text: 'Try a different specialty.',
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(Space.lg),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: Space.md),
                    itemBuilder: (_, i) => _CaregiverCard(item: list[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class _SearchField extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.search, color: c.textMuted, size: 19),
          const SizedBox(width: Space.sm),
          Expanded(
            child: TextField(
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                  fontFamily: kFontFamily, fontSize: 15, color: c.text),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Search by city or service',
                hintStyle: TextStyle(
                    color: c.textMuted, fontFamily: kFontFamily, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.brand(700) : c.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? c.brand(700) : c.border),
        ),
        child: AppText(label,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: selected ? Colors.white : c.text),
      ),
    );
  }
}

class _CaregiverCard extends StatelessWidget {
  const _CaregiverCard({required this.item});
  final CaregiverSearchItem item;

  String _specialtyLabel(String s) => switch (s) {
        'NURSING' => 'Registered Nurse',
        'PHYSIOTHERAPY' => 'Physiotherapist',
        'POST_SURGERY_CARE' => 'Post-surgery care',
        'ELDERLY_CARE' => 'Elderly care',
        'DOCTOR' => 'Doctor',
        _ => s,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final name = item.user.fullName.isEmpty ? 'Caregiver' : item.user.fullName;
    final initials = name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0]).join().toUpperCase();
    return PressScale(
      onTap: () => context.push('/customer/caregiver/${item.id}'),
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: c.brand(100),
                borderRadius: BorderRadius.circular(Radii.md),
                image: item.photoUrl != null
                    ? DecorationImage(
                        image: NetworkImage(item.photoUrl!), fit: BoxFit.cover)
                    : null,
              ),
              alignment: Alignment.center,
              child: item.photoUrl == null
                  ? AppText(initials,
                      weight: AppFontWeight.bold, color: c.brand(800))
                  : null,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(name, weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(_specialtyLabel(item.specialty),
                      variant: TypeVariant.small, color: c.textMuted, maxLines: 1),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.star_rounded, size: 15, color: c.accent(500)),
                      const SizedBox(width: 3),
                      AppText(item.ratingAverage,
                          variant: TypeVariant.small, weight: AppFontWeight.bold),
                      AppText(' (${item.ratingCount})',
                          variant: TypeVariant.small, color: c.textMuted),
                      const Spacer(),
                      AppText('Rs ${(item.ratePerVisit / 100).round()}',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: c.brand(700)),
                      AppText('/visit',
                          variant: TypeVariant.caption, color: c.textMuted),
                    ],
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
