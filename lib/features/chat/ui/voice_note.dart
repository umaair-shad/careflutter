import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/toast.dart';
import '../data/voice_player.dart';
import '../domain/chat_models.dart';
import 'chat_format.dart';
import 'chat_media.dart';

/// A voice note inside a bubble: play/pause, a seekable bar and the duration.
///
/// Playback is owned by [voicePlayerProvider], so scrolling the thread (which
/// rebuilds bubbles) never interrupts the note, and starting one note stops
/// whichever was playing.
class VoiceNoteBubble extends ConsumerWidget {
  const VoiceNoteBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.fg,
    required this.subFg,
  });

  final ChatMessage message;
  final bool isMine;
  final Color fg;
  final Color subFg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final id = message.id;

    // Narrow slice: a bubble that is not the active note only rebuilds when
    // its own cached duration changes, not on every position tick.
    final s = ref.watch(voicePlayerProvider.select((v) {
      final active = v.messageId == id;
      return (
        active: active,
        playing: active && v.playing,
        loading: active && v.loading,
        position: active ? v.position : Duration.zero,
        duration: active && v.duration > Duration.zero
            ? v.duration
            : (v.durations[id] ?? Duration.zero),
      );
    }));

    final url = message.url;
    final total = s.duration;
    final canSeek = s.active && total > Duration.zero;
    final fraction = total > Duration.zero
        ? (s.position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    final trackOn = isMine ? Colors.white : c.brand(600);
    final trackOff =
        isMine ? Colors.white.withValues(alpha: 0.32) : c.borderStrong;

    final label = s.active
        ? formatDuration(s.position)
        : (total > Duration.zero
            ? formatDuration(total)
            : formatBytes(message.sizeBytes));

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PlayButton(
          playing: s.playing,
          loading: s.loading,
          isMine: isMine,
          label: s.playing ? t('mobile.chat.pausePlayback') : t('mobile.chat.play'),
          onTap: url == null
              ? null
              : () async {
                  final ok =
                      await ref.read(voicePlayerProvider.notifier).toggle(id, url);
                  if (!ok && context.mounted) {
                    AppToast.show(context, t('mobile.chat.playFailed'),
                        error: true);
                  }
                },
        ),
        const SizedBox(width: Space.sm),
        SizedBox(
          width: 150,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SeekBar(
                fraction: fraction,
                activeColor: trackOn,
                inactiveColor: trackOff,
                onSeek: canSeek
                    ? (f) => ref.read(voicePlayerProvider.notifier).seek(
                          id,
                          Duration(
                              milliseconds:
                                  (total.inMilliseconds * f).round()),
                        )
                    : null,
              ),
              Row(
                children: [
                  Icon(LucideIcons.mic, size: 12, color: subFg),
                  const SizedBox(width: 3),
                  AppText(label,
                      variant: TypeVariant.caption,
                      color: subFg,
                      numeric: true),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The round play / pause control. 44x44 so it clears the touch-target floor.
class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.playing,
    required this.loading,
    required this.isMine,
    required this.label,
    required this.onTap,
  });

  final bool playing;
  final bool loading;
  final bool isMine;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final bg = isMine ? Colors.white.withValues(alpha: 0.18) : c.brand(50);
    final fg = isMine ? Colors.white : c.brand(700);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: kMediaControl,
          height: kMediaControl,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: isMine
                ? Border.all(color: Colors.white.withValues(alpha: 0.35))
                : null,
          ),
          child: loading
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                )
              : Icon(playing ? LucideIcons.pause : LucideIcons.play,
                  size: 19, color: fg),
        ),
      ),
    );
  }
}

/// A thin draggable progress track. Drawn by hand rather than with [Slider] so
/// it reads correctly on both the teal outgoing bubble and the light incoming
/// one, in either theme.
class _SeekBar extends StatelessWidget {
  const _SeekBar({
    required this.fraction,
    required this.activeColor,
    required this.inactiveColor,
    this.onSeek,
  });

  final double fraction;
  final Color activeColor;
  final Color inactiveColor;
  final ValueChanged<double>? onSeek;

  @override
  Widget build(BuildContext context) {
    // The bar itself is always drawn left-to-right (as media scrubbers are),
    // so the hit maths stays absolute even inside an RTL layout.
    return LayoutBuilder(
      builder: (_, constraints) {
        final width = constraints.maxWidth;
        void emit(double dx) {
          if (onSeek == null || width <= 0) return;
          onSeek!((dx / width).clamp(0.0, 1.0));
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => emit(d.localPosition.dx),
          onHorizontalDragStart: (d) => emit(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => emit(d.localPosition.dx),
          child: SizedBox(
            height: 30,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 3,
                  decoration: BoxDecoration(
                    color: inactiveColor,
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                ),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: fraction,
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: activeColor,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(fraction * 2 - 1, 0),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration:
                        BoxDecoration(color: activeColor, shape: BoxShape.circle),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
