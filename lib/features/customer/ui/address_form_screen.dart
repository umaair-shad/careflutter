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

  /// Called after a successful save.
  final VoidCallback? onDone;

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

  String? _lineError;
  String? _cityError;
  bool _saving = false;
  bool _locating = false;

  double? get _coordLat => double.tryParse(_lat.text.trim());
  double? get _coordLng => double.tryParse(_lng.text.trim());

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
    if (line.isEmpty || city.isEmpty) {
      setState(() {
        _lineError =
            line.isEmpty ? t('p4CustomerB.addressForm.lineRequired') : null;
        _cityError =
            city.isEmpty ? t('p4CustomerB.addressForm.cityRequired') : null;
      });
      return;
    }
    setState(() {
      _lineError = null;
      _cityError = null;
      _saving = true;
    });

    final label = _label.text.trim();
    final input = AddressInput(
      label: label.isEmpty ? null : label,
      addressLine: line,
      city: city,
      latitude: _lat.text.trim(),
      longitude: _lng.text.trim(),
    );

    final api = ref.read(customerApiProvider);
    try {
      if (widget.existing != null) {
        await api.updateAddress(widget.existing!.id, input);
      } else {
        await api.createAddress(input);
      }
      if (!mounted) return;
      ref.invalidate(customerAddressesProvider);
      AppToast.show(context, t('p4CustomerB.addressForm.saved'));
      widget.onDone?.call();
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
      _line.text.trim().isNotEmpty && (_city?.trim().isNotEmpty ?? false);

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
              borderRadius: BorderRadius.circular(Radii.lg + 2),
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
              borderRadius: BorderRadius.circular(Radii.lg + 2),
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
