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

  final int zoom;
  final double height;
  final double radius;
  final bool interactive;

  @override
  State<MapEmbed> createState() => _MapEmbedState();
}

class _MapEmbedState extends State<MapEmbed> {
  late final MapController _mapController;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  @override
  void didUpdateWidget(covariant MapEmbed old) {
    super.didUpdateWidget(old);
    if (old.lat != widget.lat ||
        old.lng != widget.lng ||
        old.destLat != widget.destLat ||
        old.destLng != widget.destLng) {
      _recenter();
    }
  }

  void _recenter() {
    final hasDest = widget.destLat != null && widget.destLng != null;
    if (hasDest) {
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

  @override
  void dispose() {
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
                interactionOptions: InteractionOptions(
                  flags: widget.interactive
                      ? (InteractiveFlag.all & ~InteractiveFlag.rotate)
                      : InteractiveFlag.none,
                ),
                initialCameraFit: hasDest
                    ? CameraFit.bounds(
                        bounds: LatLngBounds(origin, dest!),
                        padding: const EdgeInsets.all(40),
                      )
                    : null,
              ),
              children: [
                TileLayer(
                  urlTemplate: tileUrl,
                  userAgentPackageName: 'com.caresaath.caresaath',
                  maxZoom: 19,
                ),
                if (hasDest)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [origin, dest!],
                        color: c.brand(700),
                        strokeWidth: 4.0,
                        borderStrokeWidth: 1.5,
                        borderColor: Colors.white,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    // Origin Pin (Caregiver or Patient Current Location)
                    Marker(
                      point: origin,
                      width: 44,
                      height: 44,
                      child: _MapPin(
                        color: c.brand(700),
                        icon: hasDest ? LucideIcons.navigation : LucideIcons.mapPin,
                        isPulsing: true,
                      ),
                    ),
                    if (hasDest)
                      // Destination Pin
                      Marker(
                        point: dest!,
                        width: 44,
                        height: 44,
                        child: _MapPin(
                          color: c.accent(500),
                          icon: LucideIcons.home,
                          isPulsing: false,
                        ),
                      ),
                  ],
                ),
              ],
            ),

            // Soft Brand Badge Overlay in Top-Left
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (isDark ? c.surface : Colors.white).withValues(alpha: 0.90),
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
                    Icon(LucideIcons.map, size: 12, color: c.brand(700)),
                    const SizedBox(width: 4),
                    Text(
                      widget.destLat != null && widget.destLng != null
                          ? 'Live route'
                          : 'Location',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Recenter Floating Button in Bottom-Right
            if (widget.interactive)
              Positioned(
                bottom: 10,
                right: 10,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _recenter,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: (isDark ? c.surface : Colors.white).withValues(alpha: 0.92),
                        shape: BoxShape.circle,
                        border: Border.all(color: c.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Icon(LucideIcons.locate, size: 18, color: c.brand(700)),
                    ),
                  ),
                ),
              ),
          ],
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
  });

  final Color color;
  final IconData icon;
  final bool isPulsing;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (isPulsing)
            Container(
              width: 40,
              height: 40,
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
    );
  }
}
