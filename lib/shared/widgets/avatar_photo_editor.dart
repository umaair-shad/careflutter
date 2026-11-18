import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/i18n/messages_provider.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// Opens a full-screen, zoomable viewer for one profile photo. Used by both
/// roles so tapping an avatar always shows the picture at full size.
Future<void> openAvatarViewer(
  BuildContext context, {
  required String photoUrl,
  required String name,
}) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (_, animation, _) => FadeTransition(
        opacity: animation,
        child: _AvatarViewer(photoUrl: photoUrl, name: name),
      ),
    ),
  );
}

class _AvatarViewer extends ConsumerWidget {
  const _AvatarViewer({required this.photoUrl, required this.name});

  final String photoUrl;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Image.network(
                photoUrl,
                fit: BoxFit.contain,
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : const Center(
                        child: CircularProgressIndicator(
                            strokeWidth: 2.4, color: Colors.white),
                      ),
                errorBuilder: (_, _, _) => Icon(
                  LucideIcons.imageOff,
                  size: 56,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(Space.sm),
                child: Tooltip(
                  message: t('common.actions.close'),
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: AppText(
                  name,
                  variant: TypeVariant.small,
                  weight: AppFontWeight.semibold,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Crops [source] to a square avatar with a circular guide and returns a PNG.
///
/// This is intentionally pure Flutter: the project has no iOS Podfile, so a
/// native crop plugin would break iOS. A `RepaintBoundary` captures exactly the
/// square the user framed, while the dimming/guide overlay sits outside it and
/// never bakes into the output.
Future<XFile?> cropAvatar(BuildContext context, XFile source) {
  return Navigator.of(context).push<XFile?>(
    MaterialPageRoute<XFile?>(
      fullscreenDialog: true,
      builder: (_) => _AvatarCropScreen(source: source),
    ),
  );
}

class _AvatarCropScreen extends ConsumerStatefulWidget {
  const _AvatarCropScreen({required this.source});

  final XFile source;

  @override
  ConsumerState<_AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends ConsumerState<_AvatarCropScreen> {
  final _boundaryKey = GlobalKey();
  final _controller = TransformationController();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<XFile?> _finish() async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      final boundary =
          _boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final ui.Image snapped = await boundary.toImage(pixelRatio: 1.0);
      final ByteData? bytes =
          await snapped.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return null;
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/care_avatar_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
      return XFile(file.path, mimeType: 'image/png');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final view = MediaQuery.sizeOf(context);
    final crop = (view.width < view.height ? view.width : view.height) * 0.74;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: AppText(t('common.photo.updateAction'), color: Colors.white),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: t('common.actions.cancel'),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    final cropped = await _finish();
                    if (!context.mounted) return;
                    Navigator.of(context).pop(cropped);
                  },
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : AppText(t('common.actions.save'),
                    color: Colors.white, weight: AppFontWeight.bold),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SizedBox(
                  width: crop,
                  height: crop,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Only this boundary is captured — no overlay artifacts.
                      RepaintBoundary(
                        key: _boundaryKey,
                        child: ClipRect(
                          child: InteractiveViewer(
                            transformationController: _controller,
                            minScale: 1,
                            maxScale: 4,
                            child: Image.file(
                              File(widget.source.path),
                              fit: BoxFit.cover,
                              width: crop,
                              height: crop,
                            ),
                          ),
                        ),
                      ),
                      // Visual guide only; drawn outside the capture boundary.
                      IgnorePointer(child: CustomPaint(painter: _CircleGuidePainter())),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: AppText(
                t('common.photo.cropHint'),
                variant: TypeVariant.small,
                color: Colors.white.withValues(alpha: 0.75),
                align: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final circle =
        Rect.fromCircle(center: rect.center, radius: size.shortestSide / 2);
    final hole = Path()
      ..addRect(rect)
      ..addOval(circle)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      hole,
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
    canvas.drawCircle(
      rect.center,
      size.shortestSide / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = Colors.white
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
