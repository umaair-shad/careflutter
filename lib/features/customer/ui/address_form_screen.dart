import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/map_embed.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/address.dart';

/// Create or edit an address. Mirrors RN `AddressFormScreen`.
///
/// RN uses a Google-map pin picker to capture latitude/longitude; here those
/// are plain optional text fields.
class AddressFormScreen extends ConsumerStatefulWidget {
  const AddressFormScreen({super.key, this.existing, this.onDone});

  /// When present, the form edits this address; otherwise it creates one.
  final Address? existing;

  /// Called after a successful save with the address id, so the caller can
  /// select the new address immediately.
  final ValueChanged<String>? onDone;

  @override
  ConsumerState<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends ConsumerState<AddressFormScreen> {
  late final TextEditingController _label;
  late final TextEditingController _line;
  late final TextEditingController _lat;
  late final TextEditingController _lng;
  String? _city;

  static const _cities = [
    'Lahore',
    'Karachi',
    'Islamabad',
    'Rawalpindi',
    'Faisalabad',
    'Multan',
    'Peshawar',
    'Quetta',
    'Hyderabad',
    'Gujranwala',
  ];

  /// Backend requires decimal coordinates. When the user does not drop a GPS
  /// pin, fall back to the selected city's centre (same approach as web) so a
  /// normal address save never turns into a 400.
  static const _cityCenters = <String, ({double lat, double lng})>{
    'Lahore': (lat: 31.5204, lng: 74.3587),
    'Karachi': (lat: 24.8607, lng: 67.0011),
    'Islamabad': (lat: 33.6844, lng: 73.0479),
    'Rawalpindi': (lat: 33.6844, lng: 73.0479),
    'Faisalabad': (lat: 31.4187, lng: 73.0791),
    'Multan': (lat: 30.1575, lng: 71.5249),
    'Peshawar': (lat: 34.0151, lng: 71.5800),
    'Quetta': (lat: 30.3753, lng: 69.3451),
    'Hyderabad': (lat: 25.3960, lng: 68.3578),
    'Gujranwala': (lat: 32.1877, lng: 74.1945),
  };

  String? _lineError;
  String? _cityError;
  String? _coordsError;
  bool _saving = false;
  bool _locating = false;

  double? get _coordLat => double.tryParse(_lat.text.trim());
  double? get _coordLng => double.tryParse(_lng.text.trim());

  ({String lat, String lng})? _coordsForSave() {
    final lat = _coordLat;
    final lng = _coordLng;
    if (lat != null && lng != null) {
      return (lat: lat.toStringAsFixed(6), lng: lng.toStringAsFixed(6));
    }
    final center = _cityCenters[_city?.trim() ?? ''];
    if (center == null) return null;
    return (
      lat: center.lat.toStringAsFixed(6),
      lng: center.lng.toStringAsFixed(6),
    );
  }

  /// Capture a single GPS fix and drop it into the lat/lng controllers (the
  /// values the API is given), updating the inline map preview.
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
        _lat.text = loc.lat.toStringAsFixed(6);
        _lng.text = loc.lng.toStringAsFixed(6);
        _coordsError = null;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _label = TextEditingController(text: e?.label ?? '');
    _line = TextEditingController(text: e?.addressLine ?? '');
    _city = (e?.city == null || e!.city.isEmpty) ? null : e.city;
    _lat = TextEditingController(text: e?.latitude ?? '');
    _lng = TextEditingController(text: e?.longitude ?? '');
  }

  @override
  void dispose() {
    _label.dispose();
    _line.dispose();
    _lat.dispose();
    _lng.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = ref.read(translateProvider);
    final line = _line.text.trim();
    final city = _city?.trim() ?? '';
    final coords = _coordsForSave();
    if (line.isEmpty || city.isEmpty || coords == null) {
      setState(() {
        _lineError =
            line.isEmpty ? t('p4CustomerB.addressForm.lineRequired') : null;
        _cityError =
            city.isEmpty ? t('p4CustomerB.addressForm.cityRequired') : null;
        _coordsError =
            coords == null ? t('p4CustomerB.addressForm.coordsRequired') : null;
      });
      return;
    }
    setState(() {
      _lineError = null;
      _cityError = null;
      _coordsError = null;
      _saving = true;
    });

    final label = _label.text.trim();
    final input = AddressInput(
      label: label.isEmpty ? null : label,
      addressLine: line,
      city: city,
      latitude: coords.lat,
      longitude: coords.lng,
    );

    final api = ref.read(customerApiProvider);
    try {
      final String savedId;
      if (widget.existing != null) {
        savedId = widget.existing!.id;
        await api.updateAddress(savedId, input);
      } else {
        final created = await api.createAddress(input);
        savedId = created.id;
      }
      if (!mounted) return;
      ref.invalidate(customerAddressesProvider);
      AppToast.show(context, t('p4CustomerB.addressForm.saved'));
      widget.onDone?.call(savedId);
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The address line and a city are required — the submit button stays
  /// disabled until both are present.
  bool get _canSave =>
      _line.text.trim().isNotEmpty &&
      (_city?.trim().isNotEmpty ?? false) &&
      _coordsForSave() != null;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final editing = widget.existing != null;
    final hasCoords = _coordLat != null && _coordLng != null;

    return AppScreen(
      title: editing
          ? t('p4CustomerB.addressForm.editTitle')
          : t('p4CustomerB.addressForm.addTitle'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  label: t('p4CustomerB.addressForm.labelLabel'),
                  hint: t('p4CustomerB.addressForm.labelHint'),
                  controller: _label,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: Space.md),
                AppTextField(
                  label: t('p4CustomerB.addressForm.lineLabel'),
                  hint: t('p4CustomerB.addressForm.lineHint'),
                  controller: _line,
                  keyboardType: TextInputType.streetAddress,
                  textInputAction: TextInputAction.next,
                  errorText: _lineError,
                  onChanged: (_) => setState(() {
                    if (_lineError != null) _lineError = null;
                  }),
                ),
                const SizedBox(height: Space.md),
                AppSelectField<String>(
                  label: t('p4CustomerB.addressForm.cityLabel'),
                  value: _city,
                  placeholder: t('p4CustomerB.addressForm.cityPlaceholder'),
                  title: t('p4CustomerB.addressForm.cityLabel'),
                  errorText: _cityError,
                  options: [
                    for (final city in _cities) (value: city, label: city),
                  ],
                  onChanged: (v) => setState(() {
                    _city = v;
                    _cityError = null;
                    _coordsError = null;
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          // Coordinates are captured from the device GPS (and shown on the map
          // preview); the raw values ride in the hidden _lat/_lng controllers.
          AppText(t('p4CustomerB.addressForm.locationLabel'),
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              color: c.text),
          const SizedBox(height: Space.md),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasCoords) ...[
                  MapEmbed(
                      lat: _coordLat!,
                      lng: _coordLng!,
                      height: 224,
                      radius: Radii.md),
                  const SizedBox(height: Space.sm),
                  Row(
                    children: [
                      Icon(LucideIcons.mapPin, size: 14, color: c.brand(700)),
                      const SizedBox(width: Space.xs),
                      Expanded(
                        child: AppText(
                          t('p4CustomerB.addressForm.pinnedAt', {
                            'lat': _coordLat!.toStringAsFixed(5),
                            'lng': _coordLng!.toStringAsFixed(5),
                          }),
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                ],
                AppButton(
                  label: hasCoords
                      ? t('p4CustomerB.addressForm.updateLocation')
                      : t('p4CustomerB.addressForm.useLocation'),
                  icon: LucideIcons.locateFixed,
                  variant: ButtonVariant.secondary,
                  block: true,
                  loading: _locating,
                  onPressed: _locating ? null : _useCurrentLocation,
                ),
                if (_coordsError != null) ...[
                  const SizedBox(height: Space.sm),
                  AppText(
                    _coordsError!,
                    variant: TypeVariant.small,
                    color: c.feedback('danger600'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          AppButton(
            label: editing
                ? t('p4CustomerB.addressForm.saveChanges')
                : t('p4CustomerB.addressForm.addTitle'),
            icon: LucideIcons.check,
            block: true,
            loading: _saving,
            onPressed: (_saving || !_canSave) ? null : _save,
          ),
        ],
      ),
    );
  }
}
