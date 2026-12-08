import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../core/util/time_format.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_listing_filter_sheet.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import '../domain/pagination.dart';

typedef _SearchKey = ({
  Specialty? specialty,
  double? lat,
  double? lng,
  String? date,
  String? timeWindowStart,
  String? timeWindowEnd,
});

final caregiverSearchProvider = FutureProvider.autoDispose
    .family<Paginated<CaregiverSearchItem>, _SearchKey>((ref, key) {
  return ref.watch(customerApiProvider).searchCaregivers(
        specialty: key.specialty,
        lat: key.lat,
        lng: key.lng,
        date: key.date,
        timeWindowStart: key.timeWindowStart,
        timeWindowEnd: key.timeWindowEnd,
        limit: 30,
      );
});

/// Uses the customer's explicitly selected saved address (from Home or the
/// Find Care address pill). Returns null when "All areas" is selected so adding
/// new addresses never silently hides caregivers.
({double lat, double lng})? _savedOrigin(
    List<Address> addresses, String? preferredId) {
  if (preferredId == null) return null;
  for (final a in addresses) {
    if (a.id == preferredId) {
      final lat = double.tryParse(a.latitude.trim());
      final lng = double.tryParse(a.longitude.trim());
      if (lat != null && lng != null && lat.isFinite && lng.isFinite) {
        return (lat: lat, lng: lng);
      }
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
    ref.read(customerSpecialtyFilterProvider.notifier).select(s);
  }

  Future<void> _pickAddress(List<Address> addresses, String? currentId) async {
    final c = context.care;
    const clearSentinel = '__all__';
    final picked = await showAppSheet<String>(
      context: context,
      title: 'Filter by location',
      subtitle: 'Show all available caregivers or narrow to a saved address.',
      body: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _AddressFilterTile(
            icon: LucideIcons.globe,
            title: 'All areas',
            subtitle: 'Show all available caregivers across all cities',
            selected: currentId == null,
            onTap: () => Navigator.of(ctx).pop(clearSentinel),
          ),
          for (final a in addresses) ...[
            const SizedBox(height: Space.xs),
            _AddressFilterTile(
              icon: LucideIcons.mapPin,
              title: (a.label != null && a.label!.trim().isNotEmpty)
                  ? a.label!.trim()
                  : a.city,
              subtitle: a.addressLine,
              selected: currentId == a.id,
              onTap: () => Navigator.of(ctx).pop(a.id),
            ),
          ],
          if (addresses.isEmpty) ...[
            const SizedBox(height: Space.sm),
            AppText(
              'No saved addresses yet.',
              variant: TypeVariant.small,
              color: c.textMuted,
            ),
          ],
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final notifier = ref.read(customerQuickDraftProvider.notifier);
    if (picked == clearSentinel) {
      notifier.setAddress(null);
    } else {
      notifier.setAddress(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final effectiveSpecialty = ref.watch(customerSpecialtyFilterProvider);
    final draft = ref.watch(customerQuickDraftProvider);
    final addresses =
        ref.watch(customerAddressesProvider).asData?.value ?? const <Address>[];
    final origin = _savedOrigin(addresses, draft.addressId);
    final hasTimeFilter = draft.date != null &&
        (draft.timeFrom ?? '').isNotEmpty &&
        (draft.timeTo ?? '').isNotEmpty;
    final draftYmd = hasTimeFilter
        ? '${draft.date!.year.toString().padLeft(4, '0')}-${draft.date!.month.toString().padLeft(2, '0')}-${draft.date!.day.toString().padLeft(2, '0')}'
        : null;
    final searchKey = (
      specialty: effectiveSpecialty,
      lat: origin?.lat,
      lng: origin?.lng,
      date: draftYmd,
      timeWindowStart: hasTimeFilter ? draft.timeFrom : null,
      timeWindowEnd: hasTimeFilter ? draft.timeTo : null,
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
          const SizedBox(height: Space.xs + 2),
          Wrap(
            spacing: Space.xs + 2,
            runSpacing: Space.xs,
            children: [
              if (addresses.isNotEmpty)
                Builder(builder: (context) {
                  final selectedAddr = draft.addressId == null
                      ? null
                      : addresses
                          .where((a) => a.id == draft.addressId)
                          .firstOrNull;
                  final active = selectedAddr != null;
                  final label = active
                      ? ((selectedAddr.label != null &&
                              selectedAddr.label!.trim().isNotEmpty)
                          ? selectedAddr.label!.trim()
                          : selectedAddr.addressLine)
                      : 'All areas';
                  return InkWell(
                    onTap: () => _pickAddress(addresses, draft.addressId),
                    borderRadius: BorderRadius.circular(Radii.pill),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: active ? c.brand(50) : c.surface,
                        borderRadius: BorderRadius.circular(Radii.pill),
                        border: Border.all(
                            color: active ? c.brand(200) : c.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            active ? LucideIcons.mapPin : LucideIcons.globe,
                            size: 12,
                            color: active ? c.brand(700) : c.textMuted,
                          ),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: active ? c.brand(700) : c.text,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          if (active)
                            InkWell(
                              onTap: () => ref
                                  .read(customerQuickDraftProvider.notifier)
                                  .setAddress(null),
                              child: Icon(LucideIcons.x,
                                  size: 13, color: c.brand(700)),
                            )
                          else
                            Icon(LucideIcons.chevronDown,
                                size: 13, color: c.textMuted),
                        ],
                      ),
                    ),
                  );
                }),
              if (hasTimeFilter)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.pill),
                      border: Border.all(color: c.brand(200)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.clock, size: 11, color: c.brand(700)),
                        const SizedBox(width: 4),
                        Text(
                          '${draft.date!.day}/${draft.date!.month} · ${formatTimeRange12(draft.timeFrom!, draft.timeTo!)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: c.brand(700),
                          ),
                        ),
                        const SizedBox(width: 5),
                        GestureDetector(
                          onTap: () => ref
                              .read(customerQuickDraftProvider.notifier)
                              .clearTime(),
                          child: Icon(LucideIcons.x,
                              size: 12, color: c.brand(700)),
                        ),
                      ],
                    ),
                  ),
                if (hasActiveSort)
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
            onRefresh: () async {
              ref.invalidate(caregiverSearchProvider(searchKey));
              await ref
                  .read(caregiverSearchProvider(searchKey).future)
                  .catchError((_) => page);
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: Space.xxl),
              itemCount: list.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: Space.sm + 2),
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

    // Mirrors the booking card: avatar + title, tier badge pinned top-right,
    // reviews underneath, and the price at the end of the footer.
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
              color: c.isDark
                  ? Colors.black.withValues(alpha: 0.28)
                  : c.cardShadow,
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Avatar(
                  name: name,
                  photoUrl: item.photoUrl,
                  size: 46,
                  colorful: true,
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        name,
                        variant: TypeVariant.body,
                        weight: AppFontWeight.extrabold,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      AppText(
                        '${_specialtyLabel(item.specialty)} · ${t('p4Customer.findCare.years', {'n': exp})}',
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (item.badge != null) ...[
                  const SizedBox(width: Space.sm),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: _TierBadge(t: t, badge: item.badge!),
                  ),
                ],
              ],
            ),
            const SizedBox(height: Space.sm + 2),
            Divider(height: 1, color: c.border),
            const SizedBox(height: Space.sm + 2),
            // Full-width footer: rating on the left, city centred, price at
            // the far right.
            Row(
              children: [
                Icon(Icons.star_rounded, size: 14, color: c.accent(500)),
                const SizedBox(width: 4),
                AppText(
                  item.ratingAverage,
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                ),
                const SizedBox(width: 3),
                AppText(
                  '(${item.ratingCount})',
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                ),
                Expanded(
                  child: city == null
                      ? const SizedBox.shrink()
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.mapPin,
                                size: 13, color: c.textMuted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: AppText(
                                city,
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.semibold,
                                color: c.textMuted,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                ),
                AppText(
                  'PKR $rate',
                  variant: TypeVariant.body,
                  weight: AppFontWeight.extrabold,
                  color: c.brand(700),
                  numeric: true,
                  maxLines: 1,
                ),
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.medal, size: 11, color: fg),
          const SizedBox(width: 3),
          AppText(t('labels.caregiverBadge.$badge'),
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: fg),
        ],
      ),
    );
  }
}

class _AddressFilterTile extends StatelessWidget {
  const _AddressFilterTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: selected ? c.brand(50) : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: selected ? c.brand(600) : c.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: selected ? c.brand(700) : c.textMuted),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(
                    title,
                    weight: AppFontWeight.bold,
                    color: selected ? c.brand(800) : c.text,
                    maxLines: 1,
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    AppText(
                      subtitle,
                      variant: TypeVariant.caption,
                      color: c.textMuted,
                      maxLines: 1,
                    ),
                  ],
                ],
              ),
            ),
            if (selected)
              Icon(LucideIcons.check, size: 18, color: c.brand(700)),
          ],
        ),
      ),
    );
  }
}

