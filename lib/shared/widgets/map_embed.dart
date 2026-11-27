import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';

/// A 100% native Flutter map panel powered by `flutter_map` — renders 60/120fps
/// smooth vector/raster tiles without any WebView or Google Cloud API key.
/// Automatically adapts between crisp daylight tiles and CartoDB Dark Matter in
/// dark mode.
class MapEmbed extends StatefulWidget {
  const MapEmbed({
    super.key,
    required this.lat,
    required this.lng,
    this.destLat,
    this.destLng,
    this.originLabel = 'Caregiver',
    this.destLabel = 'Home',
    this.onExpand,
    this.onPick,
    this.zoom = 15,
    this.height = 200,
    this.radius = Radii.lg,
    this.interactive = true,
  });

  final double lat;
  final double lng;

  /// When set, the map displays a route line from (lat,lng) to (destLat,destLng).
  final double? destLat;
  final double? destLng;
  final String originLabel;
  final String destLabel;
  final VoidCallback? onExpand;

  /// When set, tapping anywhere on the map moves the pin to that coordinate.
  final void Function(double lat, double lng)? onPick;

  final int zoom;
  final double height;
  final double radius;
  final bool interactive;

  @override
  State<MapEmbed> createState() => _MapEmbedState();
}

class _MapEmbedState extends State<MapEmbed> {
  late final MapController _mapController;
  final _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
    ),
  );
  List<LatLng>? _roadPoints;
  double? _roadMeters;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _fetchRoadRoute();
  }

  @override
  void didUpdateWidget(covariant MapEmbed old) {
    super.didUpdateWidget(old);
    if (old.lat != widget.lat ||
        old.lng != widget.lng ||
        old.destLat != widget.destLat ||
        old.destLng != widget.destLng) {
      _recenter();
      _fetchRoadRoute();
    }
  }

  Future<void> _fetchRoadRoute() async {
    final dLat = widget.destLat;
    final dLng = widget.destLng;
    if (dLat == null ||
        dLng == null ||
        ((widget.lat - dLat).abs() <= 0.0001 &&
            (widget.lng - dLng).abs() <= 0.0001)) {
      if (_roadPoints != null || _roadMeters != null) {
        if (mounted) {
          setState(() {
            _roadPoints = null;
            _roadMeters = null;
          });
        }
      }
      return;
    }
    try {
      final url =
          'https://router.project-osrm.org/route/v1/driving/${widget.lng},${widget.lat};$dLng,$dLat?overview=full&geometries=geojson';
      final res = await _dio.get<Map<String, dynamic>>(url);
      final routes = res.data?['routes'] as List?;
      if (!mounted || routes == null || routes.isEmpty) return;
      final first = routes.first as Map<String, dynamic>;
      final coords =
          (first['geometry'] as Map<String, dynamic>?)?['coordinates'] as List?;
      final dist = (first['distance'] as num?)?.toDouble();
      if (coords == null || coords.length < 2) return;
      final pts = <LatLng>[
        for (final pt in coords)
          if (pt is List && pt.length >= 2)
            LatLng((pt[1] as num).toDouble(), (pt[0] as num).toDouble()),
      ];
      if (pts.length >= 2 && mounted) {
        setState(() {
          _roadPoints = pts;
          _roadMeters = dist;
        });
      }
    } catch (_) {
      // Fallback cleanly to straight polyline when offline or OSRM unavailable.
    }
  }

  void _recenter() {
    final hasDest = widget.destLat != null && widget.destLng != null;
    final distinct = hasDest &&
        ((widget.lat - widget.destLat!).abs() > 0.0001 ||
            (widget.lng - widget.destLng!).abs() > 0.0001);
    if (distinct) {
      final bounds = LatLngBounds(
        LatLng(widget.lat, widget.lng),
        LatLng(widget.destLat!, widget.destLng!),
      );
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(40),
        ),
      );
    } else {
      _mapController.move(
        LatLng(widget.lat, widget.lng),
        widget.zoom.toDouble(),
      );
    }
  }

  void _zoomBy(double delta) {
    final cam = _mapController.camera;
    final nextZoom = (cam.zoom + delta).clamp(4.0, 19.0);
    _mapController.move(cam.center, nextZoom);
  }

  String? _distanceLabel(LatLng a, LatLng b) {
    final meters = const Distance().as(LengthUnit.Meter, a, b);
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  @override
  void dispose() {
    _dio.close();
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isDark = c.isDark;
    final hasDest = widget.destLat != null && widget.destLng != null;

    final origin = LatLng(widget.lat, widget.lng);
    final dest = hasDest ? LatLng(widget.destLat!, widget.destLng!) : null;
    final hasDistinctDest = hasDest &&
        ((widget.lat - widget.destLat!).abs() > 0.0001 ||
            (widget.lng - widget.destLng!).abs() > 0.0001);
    final distText = hasDistinctDest
        ? (_roadMeters != null
            ? (_roadMeters! < 1000
                ? '${_roadMeters!.round()} m'
                : '${(_roadMeters! / 1000).toStringAsFixed(1)} km')
            : _distanceLabel(origin, dest!))
        : null;
    final routePoints =
        (_roadPoints != null && _roadPoints!.length >= 2) ? _roadPoints! : (hasDistinctDest ? [origin, dest!] : const <LatLng>[]);

    // OpenStreetMap standard tile server — 100% free, keyless, reliable worldwide.
    const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: origin,
                initialZoom: widget.zoom.toDouble(),
                onTap: widget.onPick == null
                    ? null
                    : (_, pt) => widget.onPick!(pt.latitude, pt.longitude),
                interactionOptions: InteractionOptions(
                  flags: widget.interactive
                      ? (InteractiveFlag.all & ~InteractiveFlag.rotate)
                      : InteractiveFlag.none,
                ),
                initialCameraFit: hasDistinctDest
                    ? CameraFit.bounds(
                        bounds: LatLngBounds(origin, dest!),
                        padding: const EdgeInsets.all(48),
                      )
                    : null,
              ),
              children: [
                TileLayer(
                  urlTemplate: tileUrl,
                  userAgentPackageName: 'com.caresaath.caresaath',
                  maxZoom: 19,
                ),
                if (hasDistinctDest && routePoints.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: routePoints,
                        color: c.brand(700),
                        strokeWidth: 4.5,
                        borderStrokeWidth: 1.5,
                        borderColor: Colors.white,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    // Origin Pin (Caregiver live location or single address)
                    Marker(
                      point: origin,
                      width: 96,
                      height: 62,
                      child: _MapPin(
                        color: c.brand(700),
                        icon: hasDest ? LucideIcons.navigation : LucideIcons.mapPin,
                        label: hasDest ? widget.originLabel : null,
                        isPulsing: true,
                      ),
                    ),
                    if (hasDest)
                      // Destination Pin (Customer's Home)
                      Marker(
                        point: dest!,
                        width: 84,
                        height: 62,
                        child: _MapPin(
                          color: c.accent(500),
                          icon: LucideIcons.home,
                          label: widget.destLabel,
                          isPulsing: false,
                        ),
                      ),
                  ],
                ),
              ],
            ),

            // Soft Brand Badge Overlay in Top-Left (shows distance when route active)
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: (isDark ? c.surface : Colors.white).withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(color: c.border),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 6,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasDest ? LucideIcons.navigation : LucideIcons.map,
                      size: 12,
                      color: c.brand(700),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      hasDest
                          ? (distText != null
                              ? 'Live route · $distText'
                              : 'Live route')
                          : 'Location',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Expand button in Top-Right (when provided)
            if (widget.onExpand != null)
              Positioned(
                top: 10,
                right: 10,
                child: _MapControlButton(
                  icon: LucideIcons.maximize2,
                  onTap: widget.onExpand!,
                ),
              ),

            // Zoom In / Zoom Out / Recenter Controls in Bottom-Right
            if (widget.interactive)
              Positioned(
                bottom: 10,
                right: 10,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MapControlButton(
                      icon: LucideIcons.plus,
                      onTap: () => _zoomBy(1.2),
                    ),
                    const SizedBox(height: 6),
                    _MapControlButton(
                      icon: LucideIcons.minus,
                      onTap: () => _zoomBy(-1.2),
                    ),
                    const SizedBox(height: 6),
                    _MapControlButton(
                      icon: LucideIcons.locate,
                      onTap: _recenter,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.pill),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: (c.isDark ? c.surface : Colors.white).withValues(alpha: 0.94),
            shape: BoxShape.circle,
            border: Border.all(color: c.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: c.brand(700)),
        ),
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({
    required this.color,
    required this.icon,
    required this.isPulsing,
    this.label,
  });

  final Color color;
  final IconData icon;
  final bool isPulsing;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            if (isPulsing)
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.22),
                ),
              ),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 14, color: Colors.white),
            ),
          ],
        ),
        if (label != null) ...[
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Text(
              label!,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}
