import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';

/// A rounded, interactive map panel rendered via OpenStreetMap's keyless embed
/// inside a WebView — shows a pinned point (or frames a route's two endpoints).
/// Keyless Google `output=embed` is avoided: in a WebView it either redirects to
/// the Maps app (intent:// → "page not available") or, with a desktop UA, serves
/// the full chrome'd maps.google.com. OSM's embed is clean, pannable and always
/// loads. Display only — pair with device GPS to capture coordinates.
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
    double minLat, maxLat, minLon, maxLon, mLat, mLng;
    if (destLat != null && destLng != null) {
      // Frame both endpoints; pin the destination (the patient's address).
      minLat = math.min(lat, destLat) - 0.004;
      maxLat = math.max(lat, destLat) + 0.004;
      minLon = math.min(lng, destLng) - 0.004;
      maxLon = math.max(lng, destLng) + 0.004;
      mLat = destLat;
      mLng = destLng;
    } else {
      // Street-level frame around the single point (tighter at higher zoom).
      final d = zoom >= 16 ? 0.006 : 0.012;
      minLat = lat - d;
      maxLat = lat + d;
      minLon = lng - d * 1.4;
      maxLon = lng + d * 1.4;
      mLat = lat;
      mLng = lng;
    }
    return 'https://www.openstreetmap.org/export/embed.html'
        '?bbox=$minLon%2C$minLat%2C$maxLon%2C$maxLat'
        '&layer=mapnik&marker=$mLat%2C$mLng';
  }

  @override
  State<MapEmbed> createState() => _MapEmbedState();
}

class _MapEmbedState extends State<MapEmbed> {
  late WebViewController _controller;
  bool _loading = true;
  bool? _dark;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(
        NavigationDelegate(
          // Keep the WebView on the embed; block app-redirects (intent://, geo:…).
          onNavigationRequest: (req) => req.url.startsWith('http')
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark != _dark) {
      _dark = dark;
      _load();
    }
  }

  String get _url => MapEmbed.urlFor(
        lat: widget.lat,
        lng: widget.lng,
        destLat: widget.destLat,
        destLng: widget.destLng,
        zoom: widget.zoom,
      );

  void _load() {
    setState(() => _loading = true);
    // Wrap the OSM embed in an <iframe> so we can round it, set a themed
    // backdrop, and (in dark mode) invert + hue-rotate it to a dark map.
    final dark = _dark == true;
    final bg = dark ? '#0D1312' : '#eef2f1';
    final filter = dark
        ? 'filter:invert(92%) hue-rotate(180deg) brightness(.95) contrast(.9)'
        : '';
    _controller.loadHtmlString('''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>html,body{margin:0;height:100%;background:$bg;overflow:hidden}
iframe{border:0;width:100%;height:100%;$filter}</style>
</head><body><iframe src="$_url" loading="lazy"></iframe></body></html>''');
  }

  @override
  void didUpdateWidget(covariant MapEmbed old) {
    super.didUpdateWidget(old);
    if (old.lat != widget.lat ||
        old.lng != widget.lng ||
        old.destLat != widget.destLat ||
        old.destLng != widget.destLng) {
      _load();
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
