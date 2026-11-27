import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/location/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';

const _specialtyLabels = <Specialty?, String>{
  null: 'all',
  Specialty.doctor: 'doctor',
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

/// Optional pre-selected values passed from Customer Home's quick-care card.
class EmergencyRouteArgs {
  const EmergencyRouteArgs({
    this.specialty,
    this.addressId,
    this.useGps = false,
  });

  final Specialty? specialty;
  final String? addressId;
  final bool useGps;
}

/// "Need care now" — nearby caregivers for the selected patient and address.
/// Mirrors the RN `EmergencyScreen`. Booking a nearby caregiver is routed by the
/// host via [onBook]; [onAddAddress] / [onAddPatient] open the respective flows.
class EmergencyScreen extends ConsumerStatefulWidget {
  const EmergencyScreen({
    super.key,
    this.initialSpecialty,
    this.initialAddressId,
    this.initialUseGps = false,
    this.onBook,
    this.onAddAddress,
    this.onAddPatient,
  });

  final Specialty? initialSpecialty;
  final String? initialAddressId;
  final bool initialUseGps;
  final void Function(NearbyCaregiver caregiver, String? addressId)? onBook;
  final VoidCallback? onAddAddress;
  final VoidCallback? onAddPatient;

  @override
  ConsumerState<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends ConsumerState<EmergencyScreen> {
  String? _addressId;
  Specialty? _specialty;

  @override
  void initState() {
    super.initState();
    _specialty = widget.initialSpecialty;
    _addressId = widget.initialAddressId;
    if (widget.initialUseGps) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _useCurrentLocation();
      });
    }
  }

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

  Future<void> _pickAddress(Translate t, List<Address> addresses, Address selected) async {
    final picked = await showAppSheet<({bool add, String? id})>(
      context: context,
      title: t('p4Customer.emergency.address'),
      body: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < addresses.length; i++) ...[
            if (i > 0) const SizedBox(height: Space.sm),
            Builder(builder: (ctx) {
              final a = addresses[i];
              final isSel = _gpsLat == null && a.id == selected.id;
              final c = ctx.care;
              return PressScale(
                onTap: () => Navigator.of(sheetCtx).pop((add: false, id: a.id)),
                scale: 0.99,
                child: Container(
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: isSel ? c.brand(50) : c.surface,
                    borderRadius: BorderRadius.circular(Radii.lg),
                    border: Border.all(
                      color: isSel ? c.brand(700) : c.border,
                      width: isSel ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.mapPin,
                          size: 18, color: c.brand(700)),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppText(
                              a.label?.isNotEmpty == true ? a.label! : a.city,
                              weight: AppFontWeight.bold,
                              maxLines: 1,
                            ),
                            if (a.addressLine.isNotEmpty)
                              AppText(
                                '${a.addressLine}, ${a.city}',
                                variant: TypeVariant.caption,
                                color: c.textMuted,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      if (isSel)
                        Icon(LucideIcons.circleCheck,
                            size: 18, color: c.brand(700)),
                    ],
                  ),
                ),
              );
            }),
          ],
          if (widget.onAddAddress != null) ...[
            const SizedBox(height: Space.md),
            AppButton(
              label: t('p4Customer.emergency.addAddress'),
              variant: ButtonVariant.secondary,
              icon: LucideIcons.plus,
              block: true,
              onPressed: () =>
                  Navigator.of(sheetCtx).pop((add: true, id: null)),
            ),
          ],
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked.add) {
      widget.onAddAddress?.call();
      return;
    }
    if (picked.id != null) {
      setState(() {
        _addressId = picked.id;
        _gpsLat = null;
        _gpsLng = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final addressesAsync = ref.watch(_addressesProvider);

    return AppScreen(
      title: t('p4Customer.emergency.title'),
      showBack: true,
      scroll: false,
      child: addressesAsync.when(
        loading: () => ListView(
          children: List.generate(
            4,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: Space.md),
              child: Skeleton(height: 100),
            ),
          ),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(_addressesProvider),
        ),
        data: (addresses) => _body(context, t, addresses),
      ),
    );
  }

  Widget _body(BuildContext context, Translate t, List<Address> addresses) {
    final c = context.care;
    if (addresses.isEmpty && _gpsLat == null) {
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

    final selectedAddress = addresses.isEmpty
        ? null
        : addresses.firstWhere(
            (a) => a.id == _addressId,
            orElse: () => addresses.first,
          );
    final lat = _gpsLat ??
        (selectedAddress == null
            ? null
            : double.tryParse(selectedAddress.latitude));
    final lng = _gpsLng ??
        (selectedAddress == null
            ? null
            : double.tryParse(selectedAddress.longitude));

    final locLabel = _gpsLat != null
        ? t('p4Customer.emergency.searchingLocation')
        : selectedAddress != null
            ? ((selectedAddress.label?.isNotEmpty == true)
                ? '${selectedAddress.label!}, ${selectedAddress.city}'
                : selectedAddress.city)
            : t('p4Customer.emergency.addAddress');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Compact 1-row Location selector + GPS button
        Row(
          children: [
            Expanded(
              child: PressScale(
                onTap: selectedAddress == null
                    ? widget.onAddAddress
                    : () => _pickAddress(t, addresses, selectedAddress),
                scale: 0.99,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: Space.md),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(Radii.lg),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _gpsLat != null
                            ? LucideIcons.locateFixed
                            : LucideIcons.mapPin,
                        size: 16,
                        color: c.brand(700),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: AppText(
                          locLabel,
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Icon(LucideIcons.chevronDown,
                          size: 16, color: c.textMuted),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: Space.sm),
            PressScale(
              onTap: _locating ? null : _useCurrentLocation,
              scale: 0.96,
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
                decoration: BoxDecoration(
                  color: _gpsLat != null ? c.brand(700) : c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.lg),
                  border: Border.all(
                      color: _gpsLat != null ? c.brand(700) : c.brand(200)),
                ),
                alignment: Alignment.center,
                child: _locating
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _gpsLat != null ? Colors.white : c.brand(700),
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.locateFixed,
                            size: 16,
                            color:
                                _gpsLat != null ? Colors.white : c.brand(700),
                          ),
                          const SizedBox(width: 5),
                          AppText(
                            'GPS',
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.bold,
                            color:
                                _gpsLat != null ? Colors.white : c.brand(700),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.sm + 2),
        // Compact 1-row Horizontal Service Filter Pills
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in _specialtyLabels.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(right: Space.xs + 2),
                  child: _PickChip(
                    label: t('p4Customer.emergency.filters.${entry.value}'),
                    selected: _specialty == entry.key,
                    onTap: () => setState(() => _specialty = entry.key),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.sm + 2),
        // Subtle 1122 notice (compact, doesn't push caregivers off-screen)
        _CompactDisclaimer(t: t),
        const SizedBox(height: Space.md),
        // Nearby Caregivers List — immediately visible!
        Expanded(
          child: (lat == null || lng == null)
              ? Center(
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
              : RefreshIndicator(
                  color: c.brand(700),
                  onRefresh: () async {
                    ref.invalidate(_addressesProvider);
                    final key = (lat: lat, lng: lng, specialty: _specialty);
                    ref.invalidate(_nearbyProvider(key));
                    await ref
                        .read(_nearbyProvider(key).future)
                        .catchError((_) => <NearbyCaregiver>[]);
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                        bottom:
                            MediaQuery.of(context).padding.bottom + Space.lg),
                    children: [
                      _NearbyResults(
                        t: t,
                        lat: lat,
                        lng: lng,
                        specialty: _specialty,
                        onBook: widget.onBook == null
                            ? null
                            : (cg) => widget.onBook!(
                                cg, _gpsLat == null ? selectedAddress?.id : null),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _CompactDisclaimer extends StatelessWidget {
  const _CompactDisclaimer({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 8),
      decoration: BoxDecoration(
        color: c.accent(50),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.accent(200)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.triangleAlert, size: 15, color: c.accent(700)),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppText(
              t('p4Customer.emergency.disclaimer'),
              variant: TypeVariant.caption,
              color: c.accent(700),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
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
            const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Shared avatar: photo when available, initials on any failure.
              Avatar(name: name, photoUrl: cg.photoUrl, size: 52),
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
                          const SizedBox(width: Space.sm),
                          AppText(
                            'Rs ${(cg.ratePerVisit / 100).round()}',
                            variant: TypeVariant.body,
                            weight: AppFontWeight.extrabold,
                            color: c.brand(700),
                            numeric: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: AppText(_specialtyLabel(cg.specialty),
                                variant: TypeVariant.small,
                                color: c.textMuted,
                                maxLines: 1),
                          ),
                          if (item.availableNow) _AvailableBadge(t: t),
                        ],
                      ),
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
