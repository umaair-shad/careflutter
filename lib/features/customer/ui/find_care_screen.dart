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
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import '../domain/pagination.dart';

typedef _SearchKey = ({Specialty? specialty, double? lat, double? lng});

final caregiverSearchProvider = FutureProvider.autoDispose
    .family<Paginated<CaregiverSearchItem>, _SearchKey>((ref, key) {
  return ref.watch(customerApiProvider).searchCaregivers(
        specialty: key.specialty,
        lat: key.lat,
        lng: key.lng,
        limit: 30,
      );
});

/// The first saved address with real coordinates acts as the search origin, so
/// the backend can apply service-area radius filtering. Find Care has no
/// address picker, so no coordinates are ever invented here.
({double lat, double lng})? _savedOrigin(List<Address> addresses) {
  for (final a in addresses) {
    final lat = double.tryParse(a.latitude.trim());
    final lng = double.tryParse(a.longitude.trim());
    if (lat != null && lng != null && lat.isFinite && lng.isFinite) {
      return (lat: lat, lng: lng);
    }
  }
  return null;
}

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
    final res = await showAppListingFilterSheet<void, _Sort>(
      context: context,
      title: t('p4Lists.findCare.sortTitle'),
      showSearch: false,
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
        if (res.reset) {
          _sort = _Sort.rating;
          return;
        }
        _sort = res.sort ?? _Sort.rating;
      });
    }
  }

  void _selectSpecialty(Specialty? s) {
    setState(() {
      _specialty = s;
      ref.read(customerSpecialtyFilterProvider.notifier).select(s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final globalSpecialty = ref.watch(customerSpecialtyFilterProvider);
    final effectiveSpecialty = _specialty ?? globalSpecialty;
    final addresses =
        ref.watch(customerAddressesProvider).asData?.value ?? const <Address>[];
    final origin = _savedOrigin(addresses);
    final searchKey = (
      specialty: effectiveSpecialty,
      lat: origin?.lat,
      lng: origin?.lng,
    );
    final async = ref.watch(caregiverSearchProvider(searchKey));
    final hasActiveSort = _sort != _Sort.rating;
    final specialtyTabs = [
      (spec: null, label: 'All', icon: LucideIcons.sparkles),
      (
        spec: Specialty.doctor,
        label: t('p4Lists.findCare.filterDoctor'),
        icon: LucideIcons.stethoscope
      ),
      (
        spec: Specialty.nursing,
        label: t('p4Customer.findCare.filters.nursing'),
        icon: LucideIcons.heartPulse
      ),
      (
        spec: Specialty.physiotherapy,
        label: t('p4Customer.findCare.filters.physiotherapy'),
        icon: LucideIcons.activity
      ),
      (
        spec: Specialty.postSurgeryCare,
        label: t('p4Customer.findCare.filters.postSurgery'),
        icon: LucideIcons.shieldCheck
      ),
      (
        spec: Specialty.elderlyCare,
        label: t('p4Customer.findCare.filters.elderly'),
        icon: LucideIcons.heartHandshake
      ),
    ];

    return AppScreen(
      title: t('p4Customer.findCare.title'),
      trailing: IconButton(
        icon: Icon(
          LucideIcons.slidersHorizontal,
          color: hasActiveSort ? c.brand(700) : c.text,
        ),
        onPressed: _openFilters,
        tooltip: 'Sort',
      ),
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSearchField(
            controller: _searchCtrl,
            hint: t('p4Customer.findCare.searchHint'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < specialtyTabs.length; i++) ...[
                  if (i > 0) const SizedBox(width: Space.xs + 2),
                  Builder(builder: (context) {
                    final item = specialtyTabs[i];
                    final isSelected = effectiveSpecialty == item.spec;
                    return PressScale(
                      onTap: () => _selectSpecialty(item.spec),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: isSelected ? c.brand(700) : c.surface,
                          borderRadius: BorderRadius.circular(Radii.pill),
                          border: Border.all(
                            color: isSelected ? c.brand(700) : c.border,
                            width: 1,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: c.brand(700).withValues(alpha: 0.22),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  )
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.icon,
                              size: 13,
                              color: isSelected ? Colors.white : c.textMuted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isSelected ? Colors.white : c.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
          if (hasActiveSort) ...[
            const SizedBox(height: Space.xs + 2),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.arrowUpDown,
                          size: 11, color: c.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        _sort == _Sort.price
                            ? t('p4Lists.findCare.sortPrice')
                            : t('p4Lists.findCare.sortExperience'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: c.text,
                        ),
                      ),
                      const SizedBox(width: 5),
                      GestureDetector(
                        onTap: () => setState(() => _sort = _Sort.rating),
                        child:
                            Icon(LucideIcons.x, size: 12, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: Space.md),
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
            onRetry: () => ref.invalidate(caregiverSearchProvider(searchKey))),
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
                ref.invalidate(caregiverSearchProvider(searchKey)),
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

  IconData _specialtyIcon(String s) => switch (s) {
        'DOCTOR' => LucideIcons.stethoscope,
        'NURSING' => LucideIcons.heartPulse,
        'PHYSIOTHERAPY' => LucideIcons.activity,
        'POST_SURGERY_CARE' => LucideIcons.shieldCheck,
        'ELDERLY_CARE' => LucideIcons.heartHandshake,
        _ => LucideIcons.userCheck,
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
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color:
                  c.isDark ? Colors.black.withValues(alpha: 0.3) : c.cardShadow,
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Avatar with a soft brand ring.
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.primarySoft,
                  ),
                  child: Avatar(
                      name: name,
                      photoUrl: item.photoUrl,
                      size: 44,
                      colorful: true),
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
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: c.brand(50),
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_specialtyIcon(item.specialty),
                                size: 11, color: c.brand(700)),
                            const SizedBox(width: 4),
                            AppText(_specialtyLabel(item.specialty),
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: c.brand(700),
                                maxLines: 1),
                          ],
                        ),
                      ),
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
                        color: c.primaryText,
                        maxLines: 1),
                    AppText(t('p4Lists.findCare.perVisit'),
                        variant: TypeVariant.caption,
                        color: c.textMuted,
                        maxLines: 1),
                  ],
                ),
              ],
            ),
            // No divider here — the row is its own visual separator, matching
            // the other list cards instead of adding a second stacked block.
            const SizedBox(height: Space.sm + 2),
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

