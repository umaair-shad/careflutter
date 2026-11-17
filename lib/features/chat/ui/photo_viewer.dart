import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/toast.dart';
import 'chat_media.dart';

/// One image in a thread's gallery, oldest first.
typedef ChatPhoto = ({String url, String? caption});

/// Opens the full-screen image viewer on [initialIndex], letting the user zoom
/// with [InteractiveViewer] and swipe through every photo in the thread.
Future<void> openPhotoViewer(
  BuildContext context, {
  required List<ChatPhoto> photos,
  required int initialIndex,
}) {
  if (photos.isEmpty) return Future<void>.value();
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (_, animation, _) => FadeTransition(
        opacity: animation,
        child: _PhotoViewer(photos: photos, initialIndex: initialIndex),
      ),
    ),
  );
}

class _PhotoViewer extends ConsumerStatefulWidget {
  const _PhotoViewer({required this.photos, required this.initialIndex});

  final List<ChatPhoto> photos;
  final int initialIndex;

  @override
  ConsumerState<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends ConsumerState<_PhotoViewer> {
  late final PageController _pages =
      PageController(initialPage: widget.initialIndex);
  final _transforms = <int, TransformationController>{};
  late int _index = widget.initialIndex;

  /// While a page is zoomed in, the pager must not steal the pan gesture.
  bool _zoomed = false;
  bool _chromeVisible = true;
  bool _saving = false;

  @override
  void dispose() {
    _pages.dispose();
    for (final t in _transforms.values) {
      t.dispose();
    }
    super.dispose();
  }

  TransformationController _transformFor(int i) =>
      _transforms.putIfAbsent(i, TransformationController.new);

  double _scaleOf(int i) => _transformFor(i).value.getMaxScaleOnAxis();

  void _onPageChanged(int i) {
    // Leave each page as the user left it except the one we just left, so the
    // pager keeps responding to swipes.
    _transformFor(_index).value = Matrix4.identity();
    setState(() {
      _index = i;
      _zoomed = _scaleOf(i) > 1.01;
    });
  }

  void _toggleZoom(int i) {
    final t = _transformFor(i);
    final zoomedIn = _scaleOf(i) > 1.01;
    t.value =
        zoomedIn ? Matrix4.identity() : Matrix4.diagonal3Values(2.4, 2.4, 1);
    setState(() => _zoomed = !zoomedIn);
  }

  /// Downloads the picture and hands it to the gallery. The URL the API gives
  /// out is already signed, so a plain client (no auth header) is enough.
  Future<void> _save() async {
    if (_saving) return;
    final t = ref.read(translateProvider);
    setState(() => _saving = true);
    try {
      if (!await Gal.hasPermission()) {
        if (!await Gal.requestPermission()) {
          if (mounted) {
            AppToast.show(context, t('mobile.chat.savePermission'), error: true);
          }
          return;
        }
      }
      final url = widget.photos[_index].url;
      final res = await Dio().get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = Uint8List.fromList(res.data ?? const []);
      if (bytes.isEmpty) throw const FormatException('empty image');

      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/caresaath_${DateTime.now().millisecondsSinceEpoch}'
        '${_extensionOf(url)}',
      );
      await file.writeAsBytes(bytes, flush: true);
      await Gal.putImage(file.path);
      if (mounted) AppToast.show(context, t('mobile.chat.saved'));
    } on GalException catch (e) {
      if (!mounted) return;
      AppToast.show(
        context,
        e.type == GalExceptionType.permissionDenied
            ? t('mobile.chat.savePermission')
            : t('mobile.chat.saveFailed'),
        error: true,
      );
    } catch (_) {
      if (mounted) {
        AppToast.show(context, t('mobile.chat.saveFailed'), error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _extensionOf(String url) {
    final path = Uri.tryParse(url)?.path ?? url;
    final dot = path.lastIndexOf('.');
    if (dot == -1 || path.length - dot > 6) return '.jpg';
    final ext = path.substring(dot).toLowerCase();
    return const {'.jpg', '.jpeg', '.png', '.webp', '.gif', '.heic'}
            .contains(ext)
        ? ext
        : '.jpg';
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final photo = widget.photos[_index];
    final caption = photo.caption;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kLightStatusBar,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Keep the media inside the display cut-out / gesture areas.
            SafeArea(
              top: true,
              bottom: true,
              child: PageView.builder(
                controller: _pages,
                onPageChanged: _onPageChanged,
                physics: _zoomed
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                itemCount: widget.photos.length,
                itemBuilder: (_, i) => InteractiveViewer(
                  transformationController: _transformFor(i),
                  minScale: 1,
                  maxScale: 5,
                  onInteractionEnd: (_) {
                    final zoomed = _scaleOf(i) > 1.01;
                    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
                  },
                  child: GestureDetector(
                    onTap: () =>
                        setState(() => _chromeVisible = !_chromeVisible),
                    onDoubleTap: () => _toggleZoom(i),
                    child: Center(
                      child: Image.network(
                        widget.photos[i].url,
                        fit: BoxFit.contain,
                        loadingBuilder: (_, child, progress) => progress == null
                            ? child
                            : const _ViewerSpinner(),
                        errorBuilder: (_, _, _) => Icon(
                          LucideIcons.imageOff,
                          size: 48,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Top chrome: close at the leading edge, save at the trailing edge,
            // with the counter centred between them.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedOpacity(
                opacity: _chromeVisible ? 1 : 0,
                duration: const Duration(milliseconds: 160),
                child: IgnorePointer(
                  ignoring: !_chromeVisible,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.55),
                          Colors.black.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.sm),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _ViewerAction(
                              icon: LucideIcons.x,
                              tooltip: t('common.actions.close'),
                              onTap: () => Navigator.of(context).maybePop(),
                            ),
                            if (widget.photos.length > 1)
                              AppText(
                                t('mobile.chat.ofCount', {
                                  'n': _index + 1,
                                  'total': widget.photos.length,
                                }),
                                variant: TypeVariant.small,
                                weight: AppFontWeight.semibold,
                                color: Colors.white,
                                align: TextAlign.center,
                                numeric: true,
                              ),
                            _ViewerAction(
                              icon: LucideIcons.download,
                              tooltip: t('mobile.chat.save'),
                              busy: _saving,
                              onTap: _save,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Bottom caption.
            if ((caption ?? '').isNotEmpty && _chromeVisible)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(
                      Space.lg, Space.xl, Space.lg, Space.md),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.6),
                        Colors.black.withValues(alpha: 0),
                      ],
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: AppText(caption!,
                        variant: TypeVariant.small, color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ViewerSpinner extends StatelessWidget {
  const _ViewerSpinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
            strokeWidth: 2.4, color: Colors.white),
      );
}

/// A translucent round action on the viewer's dark chrome.
class _ViewerAction extends StatelessWidget {
  const _ViewerAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Space.sm),
      child: Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: InkWell(
            onTap: busy ? null : onTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: kMediaControl,
              height: kMediaControl,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
              ),
              child: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Icon(icon, size: 20, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
