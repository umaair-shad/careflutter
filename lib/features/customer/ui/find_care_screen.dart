import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../data/customer_providers.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import '../domain/pagination.dart';

/// Specialty filter chips. `labelKey` is a full translation path so the DOCTOR
/// chip (whose label lives in p4Lists) sits alongside the p4Customer ones.
const _specialtyChips = <({Specialty? sp, String labelKey})>[
  (sp: null, labelKey: 'p4Customer.findCare.filters.all'),
  (sp: Specialty.nursing, labelKey: 'p4Customer.findCare.filters.nursing'),
  (sp: Specialty.physiotherapy, labelKey: 'p4Customer.findCare.filters.physiotherapy'),
  (sp: Specialty.postSurgeryCare, labelKey: 'p4Customer.findCare.filters.postSurgery'),
  (sp: Specialty.elderlyCare, labelKey: 'p4Customer.findCare.filters.elderly'),
  (sp: Specialty.doctor, labelKey: 'p4Lists.findCare.filterDoctor'),
];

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
  String _query = '';
  _Sort _sort = _Sort.rating;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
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
                  AppText(t('p4Customer.findCare.title'),
                      variant: TypeVariant.h2, weight: AppFontWeight.extrabold),
                  const SizedBox(height: Space.md),
                  // Sort lives beside the search field, so the screen keeps a
                  // single row of chips instead of two stacked filter rows.
                  Row(
                    children: [
                      Expanded(
                        child: _SearchField(
                          t: t,
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      _SortButton(
                        t: t,
                        selected: _sort,
                        onSelect: (s) => setState(() => _sort = s),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                children: [
                  for (final entry in _specialtyChips)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.sm),
                      child: _Chip(
                        label: t(entry.labelKey),
                        selected: _specialty == entry.sp,
                        onTap: () => setState(() => _specialty = entry.sp),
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
                  // The search field already matches city names, so a long
                  // "All cities" chip row earned no space on a phone; sorting
                  // is the control that actually helps here.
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
                  return Column(
                    children: [
                      Expanded(
                        child: list.isEmpty
                            ? Center(
                                child: EmptyView(
                                  icon: LucideIcons.searchX,
                                  title: t('p4Lists.findCare.noMatch'),
                                  text: t('p4Lists.findCare.noMatchText'),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(Space.lg),
                                itemCount: list.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: Space.md),
                                itemBuilder: (_, i) =>
                                    _CaregiverCard(t: t, item: list[i]),
                              ),
                      ),
                    ],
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
  const _SearchField({required this.t, required this.onChanged});
  final Translate t;
  final ValueChanged<String> onChanged;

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
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(
                  fontFamily: kFontFamily, fontSize: 15, color: c.text),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false,
                hintText: t('p4Customer.findCare.searchHint'),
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

/// A horizontally scrolling city filter built from the cities present in the
/// current results. A leading "All cities" chip clears the filter.
enum _Sort { rating, price, experience }

/// Compact sort control: one icon button that opens a sheet of options,
/// so the screen keeps a single chip row.
class _SortButton extends StatelessWidget {
  const _SortButton(
      {required this.t, required this.selected, required this.onSelect});
  final Translate t;
  final _Sort selected;
  final ValueChanged<_Sort> onSelect;

  static const _options = [
    (_Sort.rating, 'p4Lists.findCare.sortRating'),
    (_Sort.price, 'p4Lists.findCare.sortPrice'),
    (_Sort.experience, 'p4Lists.findCare.sortExperience'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: () => showAppSheet<void>(
        context: context,
        title: t('p4Lists.findCare.sortTitle'),
        body: (sheetCtx) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final o in _options)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  onSelect(o.$1);
                  Navigator.of(sheetCtx).pop();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: AppText(t(o.$2),
                            variant: TypeVariant.body,
                            weight: selected == o.$1
                                ? AppFontWeight.bold
                                : AppFontWeight.regular),
                      ),
                      if (selected == o.$1)
                        Icon(LucideIcons.check,
                            size: 18, color: c.primaryText),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      child: Container(
        height: 52,
        width: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.brand(50),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Icon(LucideIcons.arrowUpDown, size: 19, color: c.brand(700)),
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
        padding: const EdgeInsets.symmetric(horizontal: Space.md),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.brand(700) : c.brand(50),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: AppText(label,
            variant: TypeVariant.small,
            weight: AppFontWeight.bold,
            color: selected ? Colors.white : c.brand(700)),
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
