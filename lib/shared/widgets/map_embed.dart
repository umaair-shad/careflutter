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
  bool? _dark;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      // Desktop UA so Google serves the embeddable map instead of redirecting
      // mobile browsers to the Google Maps app (intent:// → "page not available").
      ..setUserAgent(
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36')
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
    // Google's `output=embed` map MUST be inside an <iframe> (loading it as the
    // top page is rejected with "must be used in an iframe"), so always wrap it.
    // In dark mode, invert + hue-rotate so it reads as a dark map, not a glare.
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
