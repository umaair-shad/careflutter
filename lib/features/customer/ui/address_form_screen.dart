import 'dart:async';

import 'package:dio/dio.dart';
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
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/app_sheet.dart';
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
  String? _city = 'Lahore';

  static const _cities = [
    'Lahore',
  ];

  /// Backend requires decimal coordinates. When the user does not drop a GPS
  /// pin, fall back to Lahore's centre (same approach as web) so a normal
  /// address save never turns into a 400.
  static const _cityCenters = <String, ({double lat, double lng})>{
    'Lahore': (lat: 31.5204, lng: 74.3587),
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

  /// Opens the interactive map drawer with Lahore place search + tap-to-pin.
  Future<void> _openMapPicker() async {
    final initLat = _coordLat ?? _cityCenters['Lahore']!.lat;
    final initLng = _coordLng ?? _cityCenters['Lahore']!.lng;
    final picked =
        await showAppSheet<({double lat, double lng, String? placeName})>(
      context: context,
      title: 'Pin location on map',
      subtitle: 'Search an area in Lahore or tap anywhere on the map',
      body: (sheetCtx) => _MapLocationPickerSheet(
        initialLat: initLat,
        initialLng: initLng,
        onConfirm: (res) => Navigator.of(sheetCtx).pop(res),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _lat.text = picked.lat.toStringAsFixed(6);
      _lng.text = picked.lng.toStringAsFixed(6);
      if (_line.text.trim().isEmpty &&
          (picked.placeName ?? '').trim().isNotEmpty) {
        _line.text = picked.placeName!.trim();
        _lineError = null;
      }
      _coordsError = null;
    });
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _label = TextEditingController(text: e?.label ?? '');
    _line = TextEditingController(text: e?.addressLine ?? '');
    _city = (e?.city == null || e!.city.isEmpty) ? 'Lahore' : e.city;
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

  /// Compact link-style action: text only, no button chrome, so the map
  /// picker + live location + final Save never look like competing buttons.
  Widget _textAction({required String label, required VoidCallback? onTap}) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: AppText(
          label,
          variant: TypeVariant.small,
          weight: AppFontWeight.semibold,
          color: onTap == null ? c.textMuted : c.brand(700),
          align: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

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
              borderRadius: BorderRadius.circular(Radii.xl),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasCoords) ...[
                  MapEmbed(
                    lat: _coordLat!,
                    lng: _coordLng!,
                    zoom: 15,
                    height: 170,
                    radius: Radii.lg,
                    interactive: false,
                    onExpand: _openMapPicker,
                  ),
                  const SizedBox(height: Space.sm),
                  Row(
                    children: [
                      Icon(LucideIcons.mapPin, size: 14, color: c.brand(700)),
                      const SizedBox(width: Space.xs),
                      Expanded(
                        child: AppText(
                          'Pinned (${_coordLat!.toStringAsFixed(5)}, ${_coordLng!.toStringAsFixed(5)})',
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                ],
                Row(
                  children: [
                    Expanded(
                      child: _textAction(
                        label: hasCoords ? 'Edit pin' : 'Pin on map',
                        onTap: _openMapPicker,
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: _textAction(
                        label: _locating ? 'Locating…' : 'Use live location',
                        onTap: _locating ? null : _useCurrentLocation,
                      ),
                    ),
                  ],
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
            label: 'Save',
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

typedef _SearchPlace = ({String name, double lat, double lng});

/// Interactive map drawer with Lahore place search (OpenStreetMap Nominatim) +
/// tap-anywhere pin drop.
class _MapLocationPickerSheet extends StatefulWidget {
  const _MapLocationPickerSheet({
    required this.initialLat,
    required this.initialLng,
    required this.onConfirm,
  });

  final double initialLat;
  final double initialLng;
  final ValueChanged<({double lat, double lng, String? placeName})> onConfirm;

  @override
  State<_MapLocationPickerSheet> createState() =>
      _MapLocationPickerSheetState();
}

class _MapLocationPickerSheetState extends State<_MapLocationPickerSheet> {
  final _searchCtrl = TextEditingController();
  final _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
      headers: const {'User-Agent': 'CareSaathMobile/1.0 (Lahore)'},
    ),
  );
  Timer? _debounce;
  late double _lat = widget.initialLat;
  late double _lng = widget.initialLng;
  String? _selectedPlaceName;
  bool _searching = false;
  List<_SearchPlace> _results = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _dio.close();
    super.dispose();
  }

  void _onQueryChanged(String q) {
    _debounce?.cancel();
    final trimmed = q.trim();
    if (trimmed.length < 2) {
      setState(() {
        _results = const [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () => _search(trimmed));
  }

  Future<void> _search(String query) async {
    setState(() => _searching = true);
    try {
      final res = await _dio.get<List<dynamic>>(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: {
          'q': '$query, Lahore, Pakistan',
          'format': 'json',
          'limit': 5,
          'addressdetails': 0,
        },
      );
      if (!mounted) return;
      final list = <_SearchPlace>[];
      for (final raw in (res.data ?? const [])) {
        if (raw is! Map) continue;
        final lat = double.tryParse('${raw['lat']}');
        final lng = double.tryParse('${raw['lon']}');
        final name = '${raw['display_name'] ?? ''}'.trim();
        if (lat != null && lng != null && name.isNotEmpty) {
          list.add((name: name, lat: lat, lng: lng));
        }
      }
      setState(() {
        _results = list;
        _searching = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _results = const [];
          _searching = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final mapHeight =
        (MediaQuery.of(context).size.height * 0.42).clamp(260.0, 380.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchField(
          controller: _searchCtrl,
          hint: 'Search DHA, Johar Town, Model Town, Gulberg…',
          onChanged: _onQueryChanged,
        ),
        if (_searching) ...[
          const SizedBox(height: Space.xs),
          LinearProgressIndicator(
            minHeight: 2,
            color: c.brand(700),
            backgroundColor: c.brand(50),
          ),
        ],
        if (_results.isNotEmpty) ...[
          const SizedBox(height: Space.xs),
          Container(
            constraints: const BoxConstraints(maxHeight: 170),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: c.border),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _results.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
              itemBuilder: (_, i) {
                final place = _results[i];
                final shortName = place.name.split(',').take(2).join(',').trim();
                return InkWell(
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    setState(() {
                      _lat = place.lat;
                      _lng = place.lng;
                      _selectedPlaceName = shortName;
                      _searchCtrl.text = shortName;
                      _results = const [];
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: Space.md, vertical: 10),
                    child: Row(
                      children: [
                        Icon(LucideIcons.mapPin, size: 15, color: c.brand(700)),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: AppText(
                            place.name,
                            variant: TypeVariant.caption,
                            color: c.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: Space.md),
        MapEmbed(
          lat: _lat,
          lng: _lng,
          zoom: 15,
          height: mapHeight,
          radius: Radii.xl,
          interactive: true,
          onPick: (lat, lng) => setState(() {
            _lat = lat;
            _lng = lng;
          }),
        ),
        const SizedBox(height: Space.sm),
        Row(
          children: [
            Icon(LucideIcons.mapPin, size: 14, color: c.brand(700)),
            const SizedBox(width: 6),
            Expanded(
              child: AppText(
                _selectedPlaceName != null
                    ? '$_selectedPlaceName (${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)})'
                    : 'Tap anywhere on map to move pin (${_lat.toStringAsFixed(4)}, ${_lng.toStringAsFixed(4)})',
                variant: TypeVariant.caption,
                color: c.textMuted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        AppButton(
          label: 'Confirm location',
          icon: LucideIcons.check,
          block: true,
          onPressed: () => widget.onConfirm((
            lat: _lat,
            lng: _lng,
            placeName: _selectedPlaceName,
          )),
        ),
      ],
    );
  }
}
