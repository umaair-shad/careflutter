import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_listing_filter_sheet.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import '../domain/pagination.dart';

final _searchProvider = FutureProvider.autoDispose
    .family<Paginated<CaregiverSearchItem>, Specialty?>((ref, specialty) {
  return ref.watch(customerApiProvider).searchCaregivers(specialty: specialty, limit: 30);
});

class FindCareScreen extends ConsumerStatefulWidget {
  const FindCareScreen({super.key});

  @override
  ConsumerState<FindCareScreen> createState() => _FindCareScreenState();
}

enum _Sort { rating, price, experience }

class _FindCareScreenState extends ConsumerState<FindCareScreen> {
  final _searchCtrl = TextEditingController();
  Specialty? _specialty;
  String _query = '';
  _Sort _sort = _Sort.rating;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    final t = ref.read(translateProvider);
    final res = await showAppListingFilterSheet<Specialty, _Sort>(
      context: context,
      title: t('p4Lists.findCare.sortTitle'),
      showSearch: false,
      statusLabel: 'Specialty',
      statusOptions: [
        FilterOption(Specialty.nursing, t('p4Customer.findCare.filters.nursing')),
        FilterOption(Specialty.physiotherapy, t('p4Customer.findCare.filters.physiotherapy')),
        FilterOption(Specialty.postSurgeryCare, t('p4Customer.findCare.filters.postSurgery')),
        FilterOption(Specialty.elderlyCare, t('p4Customer.findCare.filters.elderly')),
        FilterOption(Specialty.doctor, t('p4Lists.findCare.filterDoctor')),
      ],
      initialStatus: _specialty ?? ref.read(customerSpecialtyFilterProvider),
      sortLabel: 'Sort by',
      sortOptions: [
        FilterOption(_Sort.rating, t('p4Lists.findCare.sortRating')),
        FilterOption(_Sort.price, t('p4Lists.findCare.sortPrice')),
        FilterOption(_Sort.experience, t('p4Lists.findCare.sortExperience')),
      ],
      initialSort: _sort,
    );
    if (res != null && mounted) {
      setState(() {
        _specialty = res.status;
        _sort = res.sort ?? _Sort.rating;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final globalSpecialty = ref.watch(customerSpecialtyFilterProvider);
    final effectiveSpecialty = _specialty ?? globalSpecialty;
    final async = ref.watch(_searchProvider(effectiveSpecialty));
    final hasActiveFilters =
        _specialty != null || _query.isNotEmpty || _sort != _Sort.rating;

    return AppScreen(
      title: t('p4Customer.findCare.title'),
      trailing: IconButton(
        icon: Icon(
          LucideIcons.slidersHorizontal,
          color: hasActiveFilters ? c.brand(700) : c.text,
        ),
        onPressed: _openFilters,
        tooltip: 'Filter',
      ),
      scroll: false,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: Space.xs, bottom: Space.md),
            child: AppTextField(
              controller: _searchCtrl,
              hint: t('p4Customer.findCare.searchHint'),
              prefix: const Icon(LucideIcons.search, size: 20),
              onChanged: (v) => setState(() => _query = v),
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
            onRetry: () => ref.invalidate(_searchProvider(effectiveSpecialty))),
        data: (page) {
          final all = page.items;
          if (all.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.searchX,
                title: t('p4Customer.findCare.emptyTitle'),
                text: t('p4Customer.findCare.emptyText'),
              ),
            );
          }
          final q = _query.trim().toLowerCase();
          final list = all.where((it) {
            return q.isEmpty ||
                it.user.fullName.toLowerCase().contains(q) ||
                it.serviceArea.cities
                    .any((cc) => cc.toLowerCase().contains(q));
          }).toList();
          switch (_sort) {
            case _Sort.rating:
              list.sort((a, b) =>
                  (double.tryParse(b.ratingAverage) ?? 0)
                      .compareTo(double.tryParse(a.ratingAverage) ?? 0));
            case _Sort.price:
              list.sort(
                  (a, b) => a.ratePerVisit.compareTo(b.ratePerVisit));
            case _Sort.experience:
              list.sort((a, b) =>
                  (b.experienceYears ?? 0)
                      .compareTo(a.experienceYears ?? 0));
          }
          if (list.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.searchX,
                title: t('p4Lists.findCare.noMatch'),
                text: t('p4Lists.findCare.noMatchText'),
              ),
            );
          }
          return RefreshIndicator(
            color: c.brand(700),
            onRefresh: () async =>
                ref.invalidate(_searchProvider(_specialty)),
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: Space.xxl),
              itemCount: list.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: Space.md),
              itemBuilder: (_, i) =>
                  _CaregiverCard(t: t, item: list[i]),
            ),
          );
        },
      ),
    ),
  ],
),
    );
  }
}

class _CaregiverCard extends StatelessWidget {
  const _CaregiverCard({required this.t, required this.item});
  final Translate t;
  final CaregiverSearchItem item;

  String _specialtyLabel(String s) => switch (s) {
        'NURSING' => t('p4Customer.findCare.role.nurse'),
        'PHYSIOTHERAPY' => t('p4Customer.findCare.role.physiotherapist'),
        'POST_SURGERY_CARE' => t('p4Customer.findCare.role.postSurgery'),
        'ELDERLY_CARE' => t('p4Customer.findCare.role.elderly'),
        'DOCTOR' => t('p4Customer.findCare.role.doctor'),
        _ => s,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final name = item.user.fullName.isEmpty
        ? t('p4Customer.findCare.caregiverFallback')
        : item.user.fullName;
    final exp = item.experienceYears ?? 0;
    final rate = _grouped((item.ratePerVisit / 100).round());
    final city = item.serviceArea.cities.isNotEmpty
        ? item.serviceArea.cities.first
        : null;
    return PressScale(
      onTap: () => context.push('/customer/caregiver/${item.id}'),
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Avatar with a soft brand ring.
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.primarySoft,
                  ),
                  child: _Avatar(name: name, photoUrl: item.photoUrl, size: 52),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: AppText(name,
                                variant: TypeVariant.body,
                                weight: AppFontWeight.bold,
                                maxLines: 1),
                          ),
                          if (item.badge != null) ...[
                            const SizedBox(width: Space.sm),
                            _TierBadge(t: t, badge: item.badge!),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      AppText(_specialtyLabel(item.specialty),
                          variant: TypeVariant.small,
                          weight: AppFontWeight.semibold,
                          color: c.primaryText,
                          maxLines: 1),
                      if (city != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(LucideIcons.mapPin,
                                size: 13, color: c.textSubtle),
                            const SizedBox(width: 4),
                            Flexible(
                              child: AppText(city,
                                  variant: TypeVariant.caption,
                                  color: c.textMuted,
                                  maxLines: 1),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                // Rate, right-aligned and prominent.
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AppText('Rs $rate',
                        variant: TypeVariant.body,
                        weight: AppFontWeight.bold,
                        color: c.primaryText),
                    AppText(t('p4Lists.findCare.perVisit'),
                        variant: TypeVariant.caption, color: c.textMuted),
                  ],
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            Divider(height: 1, thickness: 1, color: c.border),
            const SizedBox(height: Space.md),
            Row(
              children: [
                Icon(LucideIcons.star, size: 15, color: c.accent(500)),
                const SizedBox(width: 4),
                AppText(item.ratingAverage,
                    variant: TypeVariant.small, weight: AppFontWeight.bold),
                const SizedBox(width: 3),
                AppText('(${item.ratingCount})',
                    variant: TypeVariant.caption, color: c.textMuted),
                _Dot(color: c.border),
                Icon(LucideIcons.briefcase, size: 14, color: c.textMuted),
                const SizedBox(width: 5),
                AppText(t('p4Customer.findCare.years', {'n': exp}),
                    variant: TypeVariant.small, color: c.textMuted),
                const Spacer(),
                AppText(t('p4Lists.findCare.viewProfile'),
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: c.primaryText),
                Icon(LucideIcons.chevronRight, size: 15, color: c.primaryText),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Grouped thousands (2500 → "2,500").
String _grouped(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// A small middot separator used between meta items.
class _Dot extends StatelessWidget {
  const _Dot({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm),
        child: Container(
          width: 3,
          height: 3,
          decoration: BoxDecoration(
            color: context.care.textSubtle,
            shape: BoxShape.circle,
          ),
        ),
      );
}

/// A small tier pill (Bronze…Platinum) tinted to its rank, with a medal icon.
/// The label is reused from the shared `labels.caregiverBadge` namespace.
class _TierBadge extends StatelessWidget {
  const _TierBadge({required this.t, required this.badge});
  final Translate t;
  final String badge;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final (bg, fg) = switch (badge) {
      'PLATINUM' => (c.feedback('info50'), c.feedback('info700')),
      'GOLD' => (c.accent(50), c.accent(700)),
      'SILVER' => (c.surfaceMuted, c.textMuted),
      _ => (c.brand(50), c.brand(700)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.medal, size: 12, color: fg),
          const SizedBox(width: 4),
          AppText(t('labels.caregiverBadge.$badge'),
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: fg),
        ],
      ),
    );
  }
}

/// Circular caregiver avatar: the uploaded photo, or colourful initials (a tint
/// chosen deterministically from the theme so the list reads lively).
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.photoUrl, this.size = 56});
  final String name;
  final String? photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0])
        .join()
        .toUpperCase();
    if (photoUrl != null && photoUrl!.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          photoUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              _initials(c, initials, size),
        ),
      );
    }
    return _initials(c, initials, size);
  }

  Widget _initials(dynamic c, String initials, double size) {
    final palettes = <(Color, Color)>[
      (c.brand(100), c.brand(700)),
      (c.accent(100), c.accent(700)),
      (c.feedback('info50'), c.feedback('info600')),
      (c.feedback('success50'), c.feedback('success600')),
      (c.brand(50), c.brand(800)),
    ];
    final p = palettes[name.hashCode.abs() % palettes.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: p.$1, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: AppText(initials,
          variant: TypeVariant.lead, weight: AppFontWeight.bold, color: p.$2),
    );
  }
}
