import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// Opens a signed HTML POST form (e.g. JazzCash Hosted Checkout for Bank Cards)
/// inside an in-app WebView and returns `true` when redirected with
/// `payment=paid`, `false` on `payment=failed`, or `null` if dismissed.
class HostedCheckoutSheet extends StatefulWidget {
  const HostedCheckoutSheet({
    super.key,
    required this.actionUrl,
    required this.fields,
    this.title = 'Secure Checkout',
  });

  final String actionUrl;
  final Map<String, String> fields;
  final String title;

  static Future<bool?> open(
    BuildContext context, {
    required String actionUrl,
    required Map<String, String> fields,
    String title = 'Secure Checkout',
  }) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => HostedCheckoutSheet(
          actionUrl: actionUrl,
          fields: fields,
          title: title,
        ),
      ),
    );
  }

  @override
  State<HostedCheckoutSheet> createState() => _HostedCheckoutSheetState();
}

class _HostedCheckoutSheetState extends State<HostedCheckoutSheet> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _popped = false;

  String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  String _buildAutoPostHtml() {
    final inputs = widget.fields.entries
        .map((e) =>
            '<input type="hidden" name="${_escape(e.key)}" value="${_escape(e.value)}" />')
        .join('\n');
    return '''
<!doctype html>
<html>
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body style="font-family:system-ui,sans-serif;display:flex;align-items:center;justify-content:center;min-height:100vh;color:#0b5d4b;">
  <p>Opening secure JazzCash checkout…</p>
  <form id="jc" method="POST" action="${_escape(widget.actionUrl)}">
    $inputs
  </form>
  <script>document.getElementById('jc').submit();</script>
</body>
</html>
''';
  }

  void _checkReturnUrl(String url) {
    if (_popped) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final status = uri.queryParameters['payment'];
    if (status == 'paid' || status == 'success') {
      _popped = true;
      if (mounted) Navigator.of(context).pop(true);
    } else if (status == 'failed' || status == 'cancelled') {
      _popped = true;
      if (mounted) Navigator.of(context).pop(false);
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _checkReturnUrl(url);
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (url) {
            _checkReturnUrl(url);
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: (req) {
            _checkReturnUrl(req.url);
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadHtmlString(_buildAutoPostHtml());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: c.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.x, color: c.text),
          onPressed: () => Navigator.of(context).pop(null),
        ),
        title: AppText(
          widget.title,
          variant: TypeVariant.lead,
          weight: AppFontWeight.bold,
        ),
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            const LinearProgressIndicator(minHeight: 2),
        ],
      ),
    );
  }
}
