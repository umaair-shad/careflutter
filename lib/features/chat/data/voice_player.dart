import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

/// A snapshot of the one shared voice-note player.
///
/// Only one voice note plays at a time (as in every messenger), so a single
/// player backs every bubble and [messageId] says which bubble owns it.
@immutable
class VoicePlayback {
  const VoicePlayback({
    this.messageId,
    this.playing = false,
    this.loading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.durations = const {},
  });

  /// The message currently loaded, or null when nothing is loaded.
  final String? messageId;
  final bool playing;
  final bool loading;
  final Duration position;

  /// Total length of the loaded note (zero until the player reports it).
  final Duration duration;

  /// Lengths discovered so far, per message id — lets a bubble keep showing a
  /// real duration after playback moves on to another note.
  final Map<String, Duration> durations;

  VoicePlayback copyWith({
    String? messageId,
    bool clearMessageId = false,
    bool? playing,
    bool? loading,
    Duration? position,
    Duration? duration,
    Map<String, Duration>? durations,
  }) =>
      VoicePlayback(
        messageId: clearMessageId ? null : (messageId ?? this.messageId),
        playing: playing ?? this.playing,
        loading: loading ?? this.loading,
        position: position ?? this.position,
        duration: duration ?? this.duration,
        durations: durations ?? this.durations,
      );
}

/// Drives voice-note playback for the whole app: load, play/pause, seek, and
/// the position/duration ticks the bubbles render.
class VoicePlayer extends Notifier<VoicePlayback> {
  AudioPlayer? _player;
  final _subs = <StreamSubscription<dynamic>>[];

  /// Bumped on every load so a slow `setUrl` can't resurrect an old note.
  int _generation = 0;

  @override
  VoicePlayback build() {
    ref.onDispose(() {
      for (final s in _subs) {
        s.cancel();
      }
      _subs.clear();
      _player?.dispose();
      _player = null;
    });
    return const VoicePlayback();
  }

  AudioPlayer _ensure() {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _player = player;
    _subs
      ..add(player.positionStream.listen((p) {
        if (state.messageId == null) return;
        state = state.copyWith(position: p);
      }))
      ..add(player.durationStream.listen((d) {
        final id = state.messageId;
        if (id == null || d == null) return;
        state = state.copyWith(
          duration: d,
          durations: {...state.durations, id: d},
        );
      }))
      ..add(player.playerStateStream.listen((s) {
        if (state.messageId == null) return;
        if (s.processingState == ProcessingState.completed) {
          // Rewind so the same note can be replayed from the start.
          player.pause();
          player.seek(Duration.zero);
          state = state.copyWith(
            playing: false,
            loading: false,
            position: Duration.zero,
          );
          return;
        }
        state = state.copyWith(
          playing: s.playing,
          loading: s.processingState == ProcessingState.loading ||
              s.processingState == ProcessingState.buffering,
        );
      }));
    return player;
  }

  /// Plays [messageId] from [url], or pauses/resumes it when it is already
  /// loaded. Returns false when the audio could not be opened.
  Future<bool> toggle(String messageId, String url) async {
    final player = _ensure();
    if (state.messageId == messageId) {
      try {
        if (state.playing) {
          await player.pause();
        } else {
          await player.play();
        }
        return true;
      } catch (_) {
        return false;
      }
    }

    final generation = ++_generation;
    state = VoicePlayback(
      messageId: messageId,
      loading: true,
      durations: state.durations,
    );
    try {
      await player.stop();
      final total = await player.setUrl(url);
      if (generation != _generation) return true; // superseded by another tap
      state = state.copyWith(
        duration: total ?? Duration.zero,
        durations: total == null
            ? state.durations
            : {...state.durations, messageId: total},
      );
      await player.play();
      return true;
    } catch (_) {
      if (generation == _generation) {
        state = VoicePlayback(durations: state.durations);
      }
      return false;
    }
  }

  /// Scrubs the loaded note. Ignored for any other message.
  Future<void> seek(String messageId, Duration to) async {
    if (state.messageId != messageId) return;
    final player = _player;
    if (player == null) return;
    final clamped = to < Duration.zero ? Duration.zero : to;
    state = state.copyWith(position: clamped);
    try {
      await player.seek(clamped);
    } catch (_) {/* seek on a closed source — the next tap reloads it */}
  }

  /// Stops and unloads whatever is playing (used when leaving the thread).
  Future<void> stop() async {
    _generation++;
    state = VoicePlayback(durations: state.durations);
    try {
      await _player?.stop();
    } catch (_) {/* nothing loaded */}
  }
}

/// The app-wide voice-note player. Kept alive so playback survives a rebuild.
final voicePlayerProvider =
    NotifierProvider<VoicePlayer, VoicePlayback>(VoicePlayer.new);
