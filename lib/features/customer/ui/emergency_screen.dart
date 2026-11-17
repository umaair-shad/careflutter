import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/location/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import '../domain/patient.dart';

const _specialtyLabels = <Specialty?, String>{
  null: 'all',
  Specialty.nursing: 'nursing',
  Specialty.physiotherapy: 'physiotherapy',
  Specialty.postSurgeryCare: 'postSurgery',
  Specialty.elderlyCare: 'elderly',
};

final _addressesProvider =
    FutureProvider.autoDispose<List<Address>>((ref) async {
  return ref.watch(customerApiProvider).listAddresses();
});

typedef _NearbyKey = ({double lat, double lng, Specialty? specialty});

final _nearbyProvider = FutureProvider.autoDispose
    .family<List<NearbyCaregiver>, _NearbyKey>((ref, key) async {
  final res = await ref
      .watch(customerApiProvider)
      .caregiversNearby(key.lat, key.lng, specialty: key.specialty);
  return res.items;
});

/// "Need care now" — nearby caregivers for the selected patient and address.
/// Mirrors the RN `EmergencyScreen`. Booking a nearby caregiver is routed by the
/// host via [onBook]; [onAddAddress] / [onAddPatient] open the respective flows.
class EmergencyScreen extends ConsumerStatefulWidget {
  const EmergencyScreen({
    super.key,
    this.onBook,
    this.onAddAddress,
    this.onAddPatient,
  });

  final void Function(NearbyCaregiver caregiver)? onBook;
  final VoidCallback? onAddAddress;
  final VoidCallback? onAddPatient;

  @override
  ConsumerState<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends ConsumerState<EmergencyScreen> {
  String? _patientId;
  String? _addressId;
  Specialty? _specialty;

  /// A live GPS fix. When captured it becomes the origin for the nearby search
  /// (an SOS "find care at my exact spot"), overriding the saved address coords.
  double? _gpsLat;
  double? _gpsLng;
  bool _locating = false;

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    final loc = await ref.read(locationServiceProvider).current(
      onError: (f) {
        if (mounted) AppToast.show(context, f.message, error: true);
      },
    );
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (loc != null) {
        _gpsLat = loc.lat;
        _gpsLng = loc.lng;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final patientsAsync = ref.watch(customerPatientsProvider);
    final addressesAsync = ref.watch(_addressesProvider);

    return AppScreen(
      title: t('p4Customer.emergency.title'),
      showBack: true,
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DisclaimerBanner(t: t),
          const SizedBox(height: Space.lg),
          Expanded(
            child: _combine(patientsAsync, addressesAsync),
          ),
        ],
      ),
    );
  }

  Widget _combine(
    AsyncValue<List<PatientProfile>> patientsAsync,
    AsyncValue<List<Address>> addressesAsync,
  ) {
    final t = ref.watch(translateProvider);
    if (patientsAsync.isLoading || addressesAsync.isLoading) {
      return ListView(
        children: List.generate(
          4,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: Space.md),
            child: Skeleton(height: 90),
          ),
        ),
      );
    }
    final error = patientsAsync.error ?? addressesAsync.error;
    if (error != null) {
      return ErrorView(
        error: error,
        onRetry: () {
          ref.invalidate(customerPatientsProvider);
          ref.invalidate(_addressesProvider);
        },
      );
    }

    final patients = patientsAsync.value ?? const <PatientProfile>[];
    final addresses = addressesAsync.value ?? const <Address>[];

    if (addresses.isEmpty) {
      return Center(
        child: EmptyView(
          icon: LucideIcons.mapPinPlus,
          title: t('p4Customer.emergency.addLocationTitle'),
          text: t('p4Customer.emergency.addLocationText'),
          action: AppButton(
            label: t('p4Customer.emergency.addAddress'),
            icon: LucideIcons.plus,
            onPressed: widget.onAddAddress,
          ),
        ),
      );
    }

    final selectedAddress = addresses.firstWhere(
      (a) => a.id == _addressId,
      orElse: () => addresses.first,
    );
    // A captured GPS fix wins over the saved address coordinates.
    final lat = _gpsLat ?? double.tryParse(selectedAddress.latitude);
    final lng = _gpsLng ?? double.tryParse(selectedAddress.longitude);

    return ListView(
      children: [
        _SelectorSection(
          title: t('p4Customer.emergency.patient'),
          trailing: _AddChip(
              label: t('p4Customer.emergency.add'),
              onTap: widget.onAddPatient),
          emptyText:
              patients.isEmpty ? t('p4Customer.emergency.noPatients') : null,
          children: [
            for (final p in patients)
              _PickChip(
                label: p.name.isEmpty
                    ? t('p4Customer.emergency.patientFallback')
                    : p.name,
                selected: _selectedPatientId(patients) == p.id,
                onTap: () => setState(() => _patientId = p.id),
              ),
          ],
        ),
        const SizedBox(height: Space.lg),
        _SelectorSection(
          title: t('p4Customer.emergency.address'),
          children: [
            for (final a in addresses)
              _PickChip(
                label: a.label?.isNotEmpty == true ? a.label! : a.city,
                selected: _gpsLat == null && selectedAddress.id == a.id,
                onTap: () => setState(() {
                  _addressId = a.id;
                  _gpsLat = null;
                  _gpsLng = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: Space.md),
        AppButton(
          label: _gpsLat == null
              ? t('p4Customer.emergency.useLocation')
              : t('p4Customer.emergency.searchingLocation'),
          icon: LucideIcons.locateFixed,
          variant: ButtonVariant.secondary,
          block: true,
          loading: _locating,
          onPressed: _locating ? null : _useCurrentLocation,
        ),
        // The GPS fix only narrows the nearby list; a map here was decorative.
        // Show a compact coordinate confirmation instead of a full map tile.
        if (_gpsLat != null && _gpsLng != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Row(
              children: [
                Icon(LucideIcons.mapPin,
                    size: 16, color: context.care.brand(700)),
                const SizedBox(width: Space.xs),
                AppText(
                  '${_gpsLat!.toStringAsFixed(4)}, ${_gpsLng!.toStringAsFixed(4)}',
                  variant: TypeVariant.small,
                  color: context.care.textMuted,
                ),
              ],
            ),
          ),
        const SizedBox(height: Space.lg),
        _SelectorSection(
          title: t('p4Customer.emergency.service'),
          children: [
            for (final entry in _specialtyLabels.entries)
              _PickChip(
                label: t('p4Customer.emergency.filters.${entry.value}'),
                selected: _specialty == entry.key,
                onTap: () => setState(() => _specialty = entry.key),
              ),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (lat == null || lng == null)
          Padding(
            padding: const EdgeInsets.only(top: Space.xl),
            child: EmptyView(
              icon: LucideIcons.mapPinOff,
              title: t('p4Customer.emergency.noLocationTitle'),
              text: t('p4Customer.emergency.noLocationText'),
              action: AppButton(
                label: t('p4Customer.emergency.addAddress'),
                icon: LucideIcons.plus,
                onPressed: widget.onAddAddress,
              ),
            ),
          )
        else
          _NearbyResults(
            t: t,
            lat: lat,
            lng: lng,
            specialty: _specialty,
            onBook: widget.onBook,
          ),
      ],
    );
  }

  String? _selectedPatientId(List<PatientProfile> patients) {
    if (patients.isEmpty) return null;
    if (_patientId != null && patients.any((p) => p.id == _patientId)) {
      return _patientId;
    }
    return patients.first.id;
  }
}

class _DisclaimerBanner extends StatelessWidget {
  const _DisclaimerBanner({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.dangerSoft,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.feedback('danger200')),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // White only as content ON the solid danger fill.
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: c.danger, borderRadius: BorderRadius.circular(Radii.md)),
            child: const Icon(LucideIcons.siren, color: Colors.white, size: 20),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppText(t('p4Customer.emergency.disclaimer'),
                variant: TypeVariant.small,
                color: c.feedback('danger700')),
          ),
        ],
      ),
    );
  }
}

class _SelectorSection extends StatelessWidget {
  const _SelectorSection({
    required this.title,
    required this.children,
    this.trailing,
    this.emptyText,
  });
  final String title;
  final List<Widget> children;
  final Widget? trailing;
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: AppText(title,
                  variant: TypeVariant.lead,
                  weight: AppFontWeight.extrabold,
                  color: c.text,
                  maxLines: 1),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: Space.md),
        if (emptyText != null)
          AppText(emptyText!,
              variant: TypeVariant.small, color: c.textMuted)
        else
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: children,
          ),
      ],
    );
  }
}

class _PickChip extends StatelessWidget {
  const _PickChip(
      {required this.label, required this.selected, required this.onTap});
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
        padding:
            const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
        decoration: BoxDecoration(
          color: selected ? c.brand(700) : c.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: selected ? c.brand(700) : c.border),
        ),
        child: AppText(label,
            variant: TypeVariant.small,
            weight: AppFontWeight.semibold,
            color: selected
                ? (c.isDark ? c.brand(950) : Colors.white)
                : c.text),
      ),
    );
  }
}

class _AddChip extends StatelessWidget {
  const _AddChip({required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.plus, size: 16, color: c.brand(700)),
          const SizedBox(width: 2),
          AppText(label,
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
              color: c.brand(700)),
        ],
      ),
    );
  }
}

class _NearbyResults extends ConsumerWidget {
  const _NearbyResults({
    required this.t,
    required this.lat,
    required this.lng,
    required this.specialty,
    required this.onBook,
  });
  final Translate t;
  final double lat;
  final double lng;
  final Specialty? specialty;
  final void Function(NearbyCaregiver caregiver)? onBook;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (lat: lat, lng: lng, specialty: specialty);
    final async = ref.watch(_nearbyProvider(key));
    return async.when(
      loading: () => Column(
        children: List.generate(
          3,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: Space.md),
            child: Skeleton(height: 96),
          ),
        ),
      ),
      error: (e, _) =>
          ErrorView(error: e, onRetry: () => ref.invalidate(_nearbyProvider(key))),
      data: (items) {
        if (items.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: Space.xl),
            child: EmptyView(
              icon: LucideIcons.userSearch,
              title: t('p4Customer.emergency.noNearbyTitle'),
              text: t('p4Customer.emergency.noNearbyText'),
            ),
          );
        }
        return Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              Entrance(
                delay: Duration(milliseconds: 40 * (i.clamp(0, 8))),
                child: _NearbyCard(t: t, item: items[i], onBook: onBook),
              ),
              const SizedBox(height: Space.md),
            ],
          ],
        );
      },
    );
  }
}

class _NearbyCard extends StatelessWidget {
  const _NearbyCard({required this.t, required this.item, required this.onBook});
  final Translate t;
  final NearbyCaregiver item;
  final void Function(NearbyCaregiver caregiver)? onBook;

  String _specialtyLabel(String s) => switch (s) {
        'NURSING' => t('p4Customer.emergency.role.nurse'),
        'PHYSIOTHERAPY' => t('p4Customer.emergency.role.physiotherapist'),
        'POST_SURGERY_CARE' => t('p4Customer.emergency.role.postSurgery'),
        'ELDERLY_CARE' => t('p4Customer.emergency.role.elderly'),
        'DOCTOR' => t('p4Customer.emergency.role.doctor'),
        _ => s,
      };

  String _distance(num m) =>
      m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final cg = item.caregiver;
    final name = cg.user.fullName.isEmpty
        ? t('p4Customer.emergency.caregiverFallback')
        : cg.user.fullName;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((w) => w[0])
        .join()
        .toUpperCase();
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Mint avatar circle, or the caregiver's photo when there is one.
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  shape: BoxShape.circle,
                  image: cg.photoUrl != null
                      ? DecorationImage(
                          image: NetworkImage(cg.photoUrl!), fit: BoxFit.cover)
                      : null,
                ),
                alignment: Alignment.center,
                child: cg.photoUrl == null
                    ? AppText(initials,
                        weight: AppFontWeight.extrabold, color: c.brand(700))
                    : null,
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: AppText(name,
                              variant: TypeVariant.body,
                              weight: AppFontWeight.extrabold,
                              maxLines: 1),
                        ),
                        if (item.availableNow) _AvailableBadge(t: t),
                      ],
                    ),
                    const SizedBox(height: 2),
                    AppText(_specialtyLabel(cg.specialty),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 1),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(LucideIcons.navigation,
                            size: 14, color: c.brand(600)),
                        const SizedBox(width: 4),
                        AppText(_distance(item.distanceMeters),
                            variant: TypeVariant.small,
                            weight: AppFontWeight.semibold),
                        const SizedBox(width: Space.md),
                        Icon(LucideIcons.clock,
                            size: 14, color: c.textMuted),
                        const SizedBox(width: 4),
                        AppText(
                            t('p4Customer.emergency.minutes',
                                {'n': item.etaMinutes.round()}),
                            variant: TypeVariant.small, color: c.textMuted),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          AppButton(
            label: t('p4Customer.emergency.bookNow'),
            icon: LucideIcons.zap,
            block: true,
            // TODO(route to Book): caregiversNearby is read-only; the host
            // wires the booking flow through [onBook].
            onPressed: onBook == null ? null : () => onBook!(item),
          ),
        ],
      ),
    );
  }
}

class _AvailableBadge extends StatelessWidget {
  const _AvailableBadge({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.feedback('success50'),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: AppText(t('p4Customer.emergency.availableNow'),
          variant: TypeVariant.caption,
          weight: AppFontWeight.bold,
          color: c.feedback('success700')),
    );
  }
}
