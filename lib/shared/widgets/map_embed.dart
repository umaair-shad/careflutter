import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';

/// A rounded Google Maps panel rendered via the keyless `output=embed` iframe
/// inside a WebView — shows a point, or a route between two points. Display
/// only (an embed can't return a tapped pin); pair it with the device GPS to
/// capture coordinates.
class MapEmbed extends StatefulWidget {
  const MapEmbed({
    super.key,
    required this.lat,
    required this.lng,
    this.destLat,
    this.destLng,
    this.zoom = 16,
    this.height = 190,
    this.radius = Radii.lg,
  });

  final double lat;
  final double lng;

  /// When set, the map shows a route from (lat,lng) to (destLat,destLng).
  final double? destLat;
  final double? destLng;

  final int zoom;
  final double height;
  final double radius;

  static String urlFor({
    required double lat,
    required double lng,
    double? destLat,
    double? destLng,
    int zoom = 16,
  }) {
    if (destLat != null && destLng != null) {
      return 'https://maps.google.com/maps?saddr=$lat,$lng&daddr=$destLat,$destLng&output=embed';
    }
    return 'https://maps.google.com/maps?q=$lat,$lng&z=$zoom&output=embed';
  }

  @override
  State<MapEmbed> createState() => _MapEmbedState();
}

class _MapEmbedState extends State<MapEmbed> {
  late WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadRequest(Uri.parse(_url));
  }

  String get _url => MapEmbed.urlFor(
        lat: widget.lat,
        lng: widget.lng,
        destLat: widget.destLat,
        destLng: widget.destLng,
        zoom: widget.zoom,
      );

  @override
  void didUpdateWidget(covariant MapEmbed old) {
    super.didUpdateWidget(old);
    if (old.lat != widget.lat ||
        old.lng != widget.lng ||
        old.destLat != widget.destLat ||
        old.destLng != widget.destLng) {
      setState(() => _loading = true);
      _controller.loadRequest(Uri.parse(_url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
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
          fit: StackFit.expand,
          children: [
            WebViewWidget(controller: _controller),
            if (_loading)
              Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.4, color: c.brand(600)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
