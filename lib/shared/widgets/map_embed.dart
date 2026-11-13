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


  void _load() {
    setState(() => _loading = true);
    // A Leaflet map over OSM tiles, rather than OSM's own embed page: that
    // page ships a wide "Report a problem · Make a Donation" footer that wraps
    // over the map on phone widths. Here attribution stays required but small,
    // and the pin is brand-coloured.
    final dark = _dark == true;
    final bg = dark ? '#0D1312' : '#eef2f1';
    final filter = dark
        ? 'filter:invert(92%) hue-rotate(180deg) brightness(.95) contrast(.9)'
        : '';
    final lat = widget.lat;
    final lng = widget.lng;
    final dLat = widget.destLat;
    final dLng = widget.destLng;
    final hasDest = dLat != null && dLng != null;
    final destJs = hasDest
        ? '''
  var d = L.marker([$dLat, $dLng], {icon: pin('#135C54')}).addTo(map);
  var o = L.marker([$lat, $lng], {icon: pin('#EE9B1D')}).addTo(map);
  L.polyline([[$lat, $lng], [$dLat, $dLng]],
      {color: '#135C54', weight: 3, opacity: .7, dashArray: '6 6'}).addTo(map);
  map.fitBounds(L.latLngBounds([[$lat, $lng], [$dLat, $dLng]]).pad(0.35));'''
        : '''
  L.marker([$lat, $lng], {icon: pin('#135C54')}).addTo(map);''';

    _controller.loadHtmlString('''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css">
<style>
html,body{margin:0;height:100%;background:$bg;overflow:hidden}
#m{width:100%;height:100%;$filter}
.leaflet-control-attribution{font-size:9px;line-height:13px;background:rgba(255,255,255,.72);padding:0 4px;margin:0}
.leaflet-control-attribution a{color:#4b5754;text-decoration:none}
.leaflet-control-zoom{border:0!important;box-shadow:0 1px 5px rgba(0,0,0,.18)!important}
.leaflet-control-zoom a{width:26px!important;height:26px!important;line-height:26px!important;color:#135C54!important}
</style>
</head><body><div id="m"></div>
<script src="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js"></script>
<script>
  function pin(col){
    return L.divIcon({className:'',iconSize:[20,20],iconAnchor:[10,10],
      html:'<div style="width:20px;height:20px;border-radius:50%;background:'+col+
           ';border:3px solid #fff;box-shadow:0 1px 5px rgba(0,0,0,.45)"></div>'});
  }
  var map = L.map('m', {zoomControl:true, attributionControl:true})
      .setView([$lat, $lng], ${widget.zoom});
  L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
      {maxZoom:19, attribution:'&copy; OpenStreetMap'}).addTo(map);
$destJs
</script></body></html>''');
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
