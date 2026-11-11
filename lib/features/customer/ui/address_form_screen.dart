import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
// TODO(P2 maps): map pin picker to set latitude/longitude from a dropped pin.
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
    final line = _line.text.trim();
    final city = _city?.trim() ?? '';
    if (line.isEmpty || city.isEmpty) {
      setState(() {
        _lineError = line.isEmpty ? 'Address line is required.' : null;
        _cityError = city.isEmpty ? 'City is required.' : null;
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
      AppToast.show(context, 'Address saved');
      widget.onDone?.call();
    } on ApiError catch (e) {
      if (!mounted) return;
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final editing = widget.existing != null;

    return AppScreen(
      title: editing ? 'Edit address' : 'Add address',
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'Label',
            hint: 'Home, Office… (optional)',
            controller: _label,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Address line',
            hint: 'House, street, area',
            controller: _line,
            keyboardType: TextInputType.streetAddress,
            textInputAction: TextInputAction.next,
            errorText: _lineError,
            onChanged: (_) {
              if (_lineError != null) setState(() => _lineError = null);
            },
          ),
          const SizedBox(height: Space.lg),
          AppSelectField<String>(
            label: 'City',
            value: _city,
            placeholder: 'Select a city',
            title: 'City',
            errorText: _cityError,
            options: [
              for (final city in _cities) (value: city, label: city),
            ],
            onChanged: (v) => setState(() {
              _city = v;
              _cityError = null;
            }),
          ),
          const SizedBox(height: Space.lg),
          // Coordinates are captured from the device GPS (and shown on the map
          // preview); the raw values ride in the hidden _lat/_lng controllers.
          AppText('Location (optional)',
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.textMuted),
          const SizedBox(height: Space.sm),
          AppButton(
            label: (_coordLat != null && _coordLng != null)
                ? 'Update current location'
                : 'Use my current location',
            icon: LucideIcons.locateFixed,
            variant: ButtonVariant.secondary,
            block: true,
            loading: _locating,
            onPressed: _locating ? null : _useCurrentLocation,
          ),
          if (_coordLat != null && _coordLng != null) ...[
            const SizedBox(height: Space.md),
            MapEmbed(lat: _coordLat!, lng: _coordLng!, height: 170),
            const SizedBox(height: Space.xs),
            AppText(
              'Pinned at ${_coordLat!.toStringAsFixed(5)}, '
              '${_coordLng!.toStringAsFixed(5)}',
              variant: TypeVariant.caption,
              color: c.textMuted,
            ),
          ],
          const SizedBox(height: Space.xl),
          AppButton(
            label: editing ? 'Save changes' : 'Add address',
            icon: LucideIcons.check,
            block: true,
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
