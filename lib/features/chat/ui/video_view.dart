import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:video_player/video_player.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import 'chat_media.dart';

/// Opens a video attachment full-screen with play/pause, seek and fullscreen
/// (Chewie's Material controls over `video_player`).
Future<void> openVideoPlayer(
  BuildContext context, {
  required String url,
  String? caption,
}) =>
    Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 140),
        pageBuilder: (_, animation, _) => FadeTransition(
          opacity: animation,
          child: _VideoScreen(url: url, caption: caption),
        ),
      ),
    );

class _VideoScreen extends ConsumerStatefulWidget {
  const _VideoScreen({required this.url, this.caption});
  final String url;
  final String? caption;

  @override
  ConsumerState<_VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends ConsumerState<_VideoScreen> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final video = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _video = video;
    try {
      await video.initialize();
      if (!mounted) {
        await video.dispose();
        return;
      }
      setState(() {
        _chewie = ChewieController(
          videoPlayerController: video,
          autoPlay: true,
          looping: false,
          allowFullScreen: true,
          allowMuting: true,
          showOptions: false,
          allowPlaybackSpeedChanging: false,
          materialProgressColors: ChewieProgressColors(
            playedColor: CareColors.brandFixed(300),
            handleColor: Colors.white,
            bufferedColor: Colors.white.withValues(alpha: 0.35),
            backgroundColor: Colors.white.withValues(alpha: 0.18),
          ),
          placeholder: const ColoredBox(color: Colors.black),
        );
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _chewie?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final chewie = _chewie;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kLightStatusBar,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Keep the video inside the display cut-out / gesture areas.
            SafeArea(
              top: true,
              bottom: true,
              child: Center(
                child: _failed
                    ? Icon(LucideIcons.circleAlert,
                        size: 44, color: Colors.white.withValues(alpha: 0.7))
                    : chewie == null
                        ? const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.4, color: Colors.white),
                          )
                        : AspectRatio(
                            aspectRatio:
                                _video!.value.aspectRatio <= 0
                                    ? 16 / 9
                                    : _video!.value.aspectRatio,
                            child: Chewie(controller: chewie),
                          ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: Padding(
                  padding: const EdgeInsets.all(Space.sm),
                  child: Semantics(
                    button: true,
                    label: t('common.actions.close'),
                    child: InkWell(
                      onTap: () => Navigator.of(context).maybePop(),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: kMediaControl,
                        height: kMediaControl,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.4),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22)),
                        ),
                        child: const Icon(LucideIcons.x,
                            size: 20, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if ((widget.caption ?? '').isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  color: Colors.black.withValues(alpha: 0.45),
                  padding: const EdgeInsets.fromLTRB(
                      Space.lg, Space.sm, Space.lg, Space.sm),
                  child: SafeArea(
                    top: false,
                    child: AppText(widget.caption!,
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

/// A video attachment inside a bubble: the first frame as a poster with a play
/// overlay, falling back to a dark tile when the frame can't be fetched.
///
/// The controller is created lazily and released as soon as the bubble scrolls
/// out of the list, so a thread full of videos never holds more decoders than
/// the screen shows.
class VideoThumb extends ConsumerStatefulWidget {
  const VideoThumb({
    super.key,
    required this.url,
    required this.onTap,
    this.width = 240,
  });

  final String url;
  final VoidCallback onTap;
  final double width;

  @override
  ConsumerState<VideoThumb> createState() => _VideoThumbState();
}

class _VideoThumbState extends ConsumerState<VideoThumb> {
  VideoPlayerController? _video;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final video = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _video = video;
    try {
      await video.initialize();
      await video.setVolume(0);
      await video.seekTo(Duration.zero);
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // Keep the poster fallback; tapping still opens the player.
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final video = _video;
    final size = _ready ? video!.value.size : Size.zero;
    final raw = _ready && size.height > 0 ? size.width / size.height : 4 / 3;
    final ratio = raw.clamp(0.62, 1.8).toDouble();
    final height = widget.width / ratio;
    final duration = _ready ? video!.value.duration : Duration.zero;

    return Semantics(
      button: true,
      label: t('mobile.chat.playVideo'),
      child: GestureDetector(
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.md),
          child: SizedBox(
            width: widget.width,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: c.isDark ? c.surfaceMuted : c.brand(950)),
                if (_ready)
                  FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: size.width,
                      height: size.height,
                      child: VideoPlayer(video!),
                    ),
                  )
                else
                  Center(
                    child: Icon(LucideIcons.film,
                        size: 30, color: Colors.white.withValues(alpha: 0.6)),
                  ),
                // Play affordance.
                Center(
                  child: Container(
                    width: kMediaControl + 8,
                    height: kMediaControl + 8,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.8), width: 1.5),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.only(left: 3),
                      child: Icon(LucideIcons.play,
                          size: 22, color: Colors.white),
                    ),
                  ),
                ),
                if (duration > Duration.zero)
                  Positioned(
                    left: Space.sm,
                    bottom: Space.sm,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: Space.sm, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(Radii.pill),
                      ),
                      child: AppText(
                        formatDuration(duration),
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.semibold,
                        color: Colors.white,
                        numeric: true,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
