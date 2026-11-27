import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/caregiver_profile.dart';

/// GET /caregiver/service-areas — the caregiver's current sub-city zones.
final caregiverServiceAreasProvider =
    FutureProvider.autoDispose<List<CaregiverServiceArea>>((ref) {
  return ref.watch(caregiverApiProvider).serviceAreas();
});

/// Well-known Lahore areas with their real centre coordinates. Matches the web
/// `LAHORE_AREAS` list: the chosen area's centre is sent with a coverage
/// radius. Labels are proper nouns and stay identical across locales.
const _areas = <({String label, double lat, double lng})>[
  (label: 'Johar Town', lat: 31.4697, lng: 74.2728),
  (label: 'DHA (Defence)', lat: 31.4704, lng: 74.412),
  (label: 'Gulberg', lat: 31.5204, lng: 74.3587),
  (label: 'Model Town', lat: 31.4818, lng: 74.32),
  (label: 'Allama Iqbal Town', lat: 31.51, lng: 74.28),
  (label: 'Garden Town', lat: 31.493, lng: 74.314),
  (label: 'Faisal Town', lat: 31.485, lng: 74.308),
  (label: 'Wapda Town', lat: 31.43, lng: 74.26),
  (label: 'Bahria Town', lat: 31.3684, lng: 74.181),
  (label: 'Cantt', lat: 31.5497, lng: 74.3936),
  (label: 'Township', lat: 31.458, lng: 74.31),
  (label: 'Samanabad', lat: 31.538, lng: 74.302),
  (label: 'Shadman', lat: 31.544, lng: 74.326),
  (label: 'Walled City (Old Lahore)', lat: 31.582, lng: 74.31),
];

/// Coverage radius choices (metres) — mirrors the web options.
const _radiusMeters = <int>[3000, 5000, 10000, 15000];
const _defaultRadius = 5000;

/// Sub-city coverage zones for the signed-in caregiver. An empty selection
/// means city-wide coverage (PUT with an empty list).
class ServiceAreasCard extends ConsumerWidget {
  const ServiceAreasCard({
    super.key,
    this.cities = const ['Lahore'],
    this.readOnly = false,
  });

  /// Active service cities (e.g. `['Lahore']`) shown in the card header.
  final List<String> cities;

  /// When true, renders a clean read-only summary (used on Profile Detail).
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider).scope('caregiverA.serviceAreas');
    final c = context.care;
    final async = ref.watch(caregiverServiceAreasProvider);

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Icon(LucideIcons.mapPinned, size: 19, color: c.brand(700)),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      t('title'),
                      variant: TypeVariant.lead,
                      weight: AppFontWeight.extrabold,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 1),
                    AppText(
                      cities.isEmpty ? 'Lahore' : cities.join(', '),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.semibold,
                      color: c.brand(700),
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          AppText(
            t('description'),
            variant: TypeVariant.small,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.md),
          async.when(
            loading: () => const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Skeleton(height: 44, radius: Radii.md),
                SizedBox(height: Space.sm),
                Skeleton(height: 44, radius: Radii.md),
              ],
            ),
            error: (e, _) => ErrorView(
              error: e,
              onRetry: () => ref.invalidate(caregiverServiceAreasProvider),
            ),
            // Keyed on the saved data so the form re-seeds after a save.
            data: (areas) => readOnly
                ? _ServiceAreasReadOnly(areas: areas)
                : _ServiceAreasForm(
                    key: ValueKey(
                      areas
                          .map((a) => '${a.label}:${a.radiusMeters}')
                          .join('|'),
                    ),
                    initial: areas,
                  ),
          ),
        ],
      ),
    );
  }
}

class _ServiceAreasReadOnly extends ConsumerWidget {
  const _ServiceAreasReadOnly({required this.areas});
  final List<CaregiverServiceArea> areas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider).scope('caregiverA.serviceAreas');
    final c = context.care;
    final labels = areas
        .map((a) => a.label ?? '')
        .where((l) => l.isNotEmpty)
        .toList();
    final radiusMeters =
        areas.isNotEmpty ? areas.first.radiusMeters : _defaultRadius;
    final radiusLabel = t('radiusKm', {'n': (radiusMeters / 1000).round()});

    if (labels.isEmpty) {
      return _SummaryHint(text: t('wholeCity'), icon: LucideIcons.globe);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: AppText(
                t('areasLabel'),
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.text,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
              child: AppText(
                '${labels.length} · $radiusLabel',
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: c.brand(700),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final label in labels)
              _ZoneChip(
                label: label,
                removeLabel: '',
                onRemove: null,
              ),
          ],
        ),
      ],
    );
  }
}

class _ServiceAreasForm extends ConsumerStatefulWidget {
  const _ServiceAreasForm({super.key, required this.initial});
  final List<CaregiverServiceArea> initial;

  @override
  ConsumerState<_ServiceAreasForm> createState() => _ServiceAreasFormState();
}

class _ServiceAreasFormState extends ConsumerState<_ServiceAreasForm> {
  late final List<String> _labels = widget.initial
      .map((a) => a.label ?? '')
      .where((label) => _areas.any((area) => area.label == label))
      .toList();
  late int _radius = _seedRadius();

  bool _saving = false;

  Translate get _t =>
      ref.read(translateProvider).scope('caregiverA.serviceAreas');

  int _seedRadius() {
    for (final a in widget.initial) {
      if (_radiusMeters.contains(a.radiusMeters)) return a.radiusMeters;
    }
    return _defaultRadius;
  }

  String get _radiusLabel =>
      _t('radiusKm', {'n': (_radius / 1000).round()});

  Future<void> _pickAreas() async {
    final t = _t;
    final picked = await showAppSheet<List<String>>(
      context: context,
      title: t('areasLabel'),
      subtitle: t('areasHint'),
      body: (ctx) => _AreaMultiPickerBody(
        initialSelected: _labels,
        onDone: (selected) => Navigator.of(ctx).pop(selected),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _labels
          ..clear()
          ..addAll(picked);
      });
    }
  }

  Future<void> _save() async {
    final t = _t;
    setState(() => _saving = true);
    try {
      final areas = <ServiceAreaInput>[];
      for (final label in _labels) {
        final a = _areas.firstWhere((area) => area.label == label);
        areas.add(ServiceAreaInput(
          city: 'Lahore',
          label: a.label,
          lat: a.lat,
          lng: a.lng,
          radiusMeters: _radius,
        ));
      }
      await ref.read(caregiverApiProvider).setServiceAreas(areas);
      ref.invalidate(caregiverServiceAreasProvider);
      if (mounted) AppToast.show(context, t('saved'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (mounted) AppToast.show(context, t('saveError'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: AppText(
                t('areasLabel'),
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.text,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: _labels.isEmpty ? c.surfaceMuted : c.brand(50),
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
              child: AppText(
                _labels.isEmpty
                    ? 'Whole city'
                    : '${_labels.length} · $_radiusLabel',
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: _labels.isEmpty ? c.textMuted : c.brand(700),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        if (_labels.isEmpty)
          _SummaryHint(text: t('wholeCity'), icon: LucideIcons.globe)
        else ...[
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final label in _labels)
                _ZoneChip(
                  label: label,
                  removeLabel: t('removeArea'),
                  onRemove: _saving
                      ? null
                      : () => setState(() => _labels.remove(label)),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
          AppText(
            t('radiusLabel'),
            variant: TypeVariant.small,
            weight: AppFontWeight.bold,
            color: c.text,
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              for (var i = 0; i < _radiusMeters.length; i++) ...[
                if (i > 0) const SizedBox(width: Space.xs),
                Expanded(
                  child: _RadiusPill(
                    label: t('radiusKm', {'n': (_radiusMeters[i] / 1000).round()}),
                    selected: _radius == _radiusMeters[i],
                    onTap: _saving
                        ? null
                        : () => setState(() => _radius = _radiusMeters[i]),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: Space.md),
          _SummaryHint(
            text: t('summary', {
              'radius': _radiusLabel,
              'areas': _labels.join(', '),
            }),
            icon: LucideIcons.mapPin,
          ),
        ],
        const SizedBox(height: Space.md),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: _labels.isEmpty ? 'Add' : 'Edit',
                icon: _labels.isEmpty ? LucideIcons.plus : LucideIcons.slidersHorizontal,
                variant: ButtonVariant.secondary,
                block: true,
                onPressed: _saving ? null : _pickAreas,
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: AppButton(
                label: 'Save',
                icon: LucideIcons.check,
                block: true,
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AreaMultiPickerBody extends StatefulWidget {
  const _AreaMultiPickerBody({
    required this.initialSelected,
    required this.onDone,
  });

  final List<String> initialSelected;
  final ValueChanged<List<String>> onDone;

  @override
  State<_AreaMultiPickerBody> createState() => _AreaMultiPickerBodyState();
}

class _AreaMultiPickerBodyState extends State<_AreaMultiPickerBody> {
  late final Set<String> _selected = widget.initialSelected.toSet();
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final filtered = _areas
        .where((a) =>
            _query.isEmpty ||
            a.label.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchField(
          controller: _searchCtrl,
          hint: 'Search Lahore areas…',
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: Space.md),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.42,
          ),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: Space.xs),
            itemBuilder: (_, i) {
              final area = filtered[i];
              final isSelected = _selected.contains(area.label);
              return InkWell(
                onTap: () => setState(() {
                  if (!isSelected) {
                    _selected.add(area.label);
                  } else {
                    _selected.remove(area.label);
                  }
                }),
                borderRadius: BorderRadius.circular(Radii.md),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? c.brand(50) : c.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(
                      color: isSelected ? c.brand(600) : c.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.mapPin,
                        size: 16,
                        color: isSelected ? c.brand(700) : c.textMuted,
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: AppText(
                          area.label,
                          weight: isSelected
                              ? AppFontWeight.bold
                              : AppFontWeight.semibold,
                          color: isSelected ? c.brand(800) : c.text,
                          maxLines: 1,
                        ),
                      ),
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? c.brand(600) : Colors.transparent,
                          border: Border.all(
                            color: isSelected ? c.brand(600) : c.border,
                            width: 1.5,
                          ),
                        ),
                        child: isSelected
                            ? const Icon(LucideIcons.check,
                                size: 13, color: Colors.white)
                            : null,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: Space.md),
        Row(
          children: [
            if (_selected.isNotEmpty) ...[
              Expanded(
                child: AppButton(
                  label: 'Clear all',
                  variant: ButtonVariant.secondary,
                  onPressed: () => setState(() => _selected.clear()),
                ),
              ),
              const SizedBox(width: Space.sm),
            ],
            Expanded(
              flex: 2,
              child: AppButton(
                label: _selected.isEmpty
                    ? 'Whole city'
                    : 'Done (${_selected.length})',
                icon: LucideIcons.check,
                onPressed: () => widget.onDone(_selected.toList()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ZoneChip extends StatelessWidget {
  const _ZoneChip({
    required this.label,
    required this.removeLabel,
    required this.onRemove,
  });
  final String label;
  final String removeLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.only(left: 11, right: 6, top: 7, bottom: 7),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: c.brand(200)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.mapPin, size: 14, color: c.brand(700)),
          const SizedBox(width: 5),
          AppText(
            label,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: c.brand(800),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            Semantics(
              label: removeLabel,
              button: true,
              child: InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(LucideIcons.x, size: 14, color: c.brand(700)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RadiusPill extends StatelessWidget {
  const _RadiusPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.brand(600) : c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: selected ? c.brand(600) : c.border),
        ),
        child: AppText(
          label,
          variant: TypeVariant.small,
          weight: AppFontWeight.bold,
          color: selected
              ? (c.isDark ? c.brand(950) : Colors.white)
              : c.text,
          maxLines: 1,
        ),
      ),
    );
  }
}

class _SummaryHint extends StatelessWidget {
  const _SummaryHint({required this.text, required this.icon});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.brand(200)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: c.brand(700)),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppText(
              text,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.brand(800),
            ),
          ),
        ],
      ),
    );
  }
}
