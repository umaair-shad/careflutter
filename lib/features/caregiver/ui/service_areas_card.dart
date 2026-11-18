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
import '../../../shared/widgets/app_fields.dart';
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
/// `LAHORE_AREAS` list: no map picker, the chosen area's centre is sent with a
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
/// means city-wide coverage (PUT with an empty list). Mirrors the web
/// `ServiceAreasCard`: load current zones, add/remove predefined areas, choose a
/// radius and save through PUT /caregiver/service-areas.
class ServiceAreasCard extends ConsumerWidget {
  const ServiceAreasCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider).scope('caregiverA.serviceAreas');
    final c = context.care;
    final async = ref.watch(caregiverServiceAreasProvider);

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppText(t('title'),
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold),
          const SizedBox(height: Space.xs),
          AppText(t('description'),
              variant: TypeVariant.small, color: c.textMuted),
          const SizedBox(height: Space.md),
          async.when(
            loading: () => const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Skeleton(height: 48),
                SizedBox(height: Space.sm),
                Skeleton(height: 48),
              ],
            ),
            error: (e, _) => ErrorView(
              error: e,
              onRetry: () => ref.invalidate(caregiverServiceAreasProvider),
            ),
            // Keyed on the saved data so the form re-seeds after a save.
            data: (areas) => _ServiceAreasForm(
              key: ValueKey(
                  areas.map((a) => '${a.label}:${a.radiusMeters}').join('|')),
              initial: areas,
            ),
          ),
        ],
      ),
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

  Future<void> _addArea() async {
    final available = _areas
        .where((a) => !_labels.contains(a.label))
        .map((a) => a.label)
        .toList();
    if (available.isEmpty) return;
    final t = _t;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppText(t('areasLabel'),
                    variant: TypeVariant.title, weight: AppFontWeight.bold),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final label in available)
                    ListTile(
                      title: AppText(label),
                      onTap: () => Navigator.of(ctx).pop(label),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _labels.add(picked));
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
        AppText(t('areasLabel'),
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: c.textMuted),
        const SizedBox(height: Space.xs),
        AppText(t('areasHint'), variant: TypeVariant.caption, color: c.textMuted),
        const SizedBox(height: Space.sm),
        if (_labels.isEmpty)
          _SummaryHint(text: t('wholeCity'), icon: LucideIcons.mapPin)
        else ...[
          for (final label in _labels)
            _ZoneRow(
              label: label,
              removeLabel: t('removeArea'),
              onRemove: _saving
                  ? null
                  : () => setState(() => _labels.remove(label)),
            ),
          const SizedBox(height: Space.md),
          AppSelectField<int>(
            label: t('radiusLabel'),
            value: _radius,
            options: [
              for (final r in _radiusMeters)
                (
                  value: r,
                  label: t('radiusKm', {'n': (r / 1000).round()}),
                ),
            ],
            onChanged: (v) => setState(() => _radius = v),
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
                label: t('addArea'),
                icon: LucideIcons.plus,
                variant: ButtonVariant.secondary,
                block: true,
                onPressed: _saving || _labels.length >= _areas.length
                    ? null
                    : _addArea,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: t('save'),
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

class _ZoneRow extends StatelessWidget {
  const _ZoneRow({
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
      margin: const EdgeInsets.only(bottom: Space.sm),
      padding: const EdgeInsets.symmetric(
          horizontal: Space.md, vertical: Space.sm),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.mapPin, size: 17, color: c.brand(700)),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppText(label, weight: AppFontWeight.semibold, maxLines: 2),
          ),
          if (onRemove != null)
            IconButton(
              icon: Icon(LucideIcons.trash2,
                  size: 18, color: c.feedback('danger600')),
              onPressed: onRemove,
              tooltip: removeLabel,
            ),
        ],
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
            child: AppText(text,
                variant: TypeVariant.small,
                weight: AppFontWeight.semibold,
                color: c.brand(800)),
          ),
        ],
      ),
    );
  }
}
