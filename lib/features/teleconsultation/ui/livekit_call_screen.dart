import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/toast.dart';

/// Tracks which teleconsultation LiveKit room is currently open so global
/// incoming-call listeners never echo-ring on top of an active call.
String? activeLiveKitTeleconsultId;

/// Full-screen LiveKit video consultation room for both Customer & Doctor.
class LiveKitTeleconsultCallScreen extends StatefulWidget {
  const LiveKitTeleconsultCallScreen({
    super.key,
    this.teleconsultationId,
    required this.serverUrl,
    required this.token,
    required this.peerName,
  });

  final String? teleconsultationId;
  final String serverUrl;
  final String token;
  final String peerName;

  @override
  State<LiveKitTeleconsultCallScreen> createState() =>
      _LiveKitTeleconsultCallScreenState();
}

class _LiveKitTeleconsultCallScreenState
    extends State<LiveKitTeleconsultCallScreen> {
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  bool _connecting = true;
  bool _reconnecting = false;
  bool _hadRemoteParticipant = false;
  bool _leaving = false;
  String? _error;
  bool _micOn = true;
  bool _camOn = true;
  bool _speakerOn = true;
  bool _frontCamera = true;
  bool _busyCam = false;
  bool _busyMic = false;
  int _elapsedSec = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    if (widget.teleconsultationId != null) {
      activeLiveKitTeleconsultId = widget.teleconsultationId;
    }
    unawaited(WakelockPlus.enable().catchError((_) {}));
    _connect();
  }

  Future<void> _connect() async {
    Room? room;
    EventsListener<RoomEvent>? listener;
    try {
      await [Permission.microphone, Permission.camera].request();

      room = Room(
        roomOptions: const RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultAudioCaptureOptions: AudioCaptureOptions(
            echoCancellation: true,
            noiseSuppression: true,
          ),
          defaultCameraCaptureOptions: CameraCaptureOptions(
            cameraPosition: CameraPosition.front,
          ),
        ),
      );

      listener = room.createListener();
      listener
        ..on<RoomDisconnectedEvent>((_) {
          if (!_leaving && mounted) {
            _leaving = true;
            Navigator.of(context).maybePop();
          }
        })
        ..on<RoomReconnectingEvent>((_) {
          if (mounted) setState(() => _reconnecting = true);
        })
        ..on<RoomReconnectedEvent>((_) {
          if (mounted) setState(() => _reconnecting = false);
        })
        ..on<ParticipantConnectedEvent>((_) {
          _hadRemoteParticipant = true;
          _refresh();
        })
        ..on<ParticipantDisconnectedEvent>((_) => _refresh())
        ..on<TrackSubscribedEvent>((_) {
          _hadRemoteParticipant = true;
          _refresh();
        })
        ..on<TrackUnsubscribedEvent>((_) => _refresh())
        ..on<TrackMutedEvent>((_) => _refresh())
        ..on<TrackUnmutedEvent>((_) => _refresh())
        ..on<LocalTrackPublishedEvent>((_) => _refresh())
        ..on<LocalTrackUnpublishedEvent>((_) => _refresh());

      // Assign before awaiting connect so dispose() always cleans up on early exit.
      _room = room;
      _listener = listener;

      await room.connect(widget.serverUrl, widget.token);
      if (room.remoteParticipants.isNotEmpty) {
        _hadRemoteParticipant = true;
      }
      await AudioManager.instance
          .setSpeakerOutputPreferred(true)
          .catchError((_) {});

      try {
        await room.localParticipant?.setMicrophoneEnabled(true);
      } catch (_) {
        _micOn = false;
      }
      try {
        await room.localParticipant?.setCameraEnabled(true);
      } catch (_) {
        _camOn = false;
      }

      if (!mounted) {
        await listener.dispose();
        await room.disconnect();
        await room.dispose();
        _room = null;
        _listener = null;
        return;
      }

      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsedSec++);
      });
      setState(() => _connecting = false);
    } catch (e) {
      await listener?.dispose();
      await room?.disconnect().catchError((_) {});
      await room?.dispose().catchError((_) => false);
      if (_room == room) _room = null;
      if (_listener == listener) _listener = null;
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _error = e.toString();
      });
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (widget.teleconsultationId != null &&
        activeLiveKitTeleconsultId == widget.teleconsultationId) {
      activeLiveKitTeleconsultId = null;
    }
    unawaited(WakelockPlus.disable().catchError((_) {}));
    _ticker?.cancel();
    final l = _listener;
    _listener = null;
    if (l != null) unawaited(l.dispose());
    final r = _room;
    _room = null;
    if (r != null) {
      unawaited(r.disconnect().then((_) => r.dispose()).catchError((_) => false));
    }
    super.dispose();
  }

  VideoTrack? _remoteVideoTrack() {
    final room = _room;
    if (room == null) return null;
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.videoTrackPublications) {
        if (pub.subscribed && !pub.muted && pub.track is VideoTrack) {
          return pub.track as VideoTrack;
        }
      }
    }
    return null;
  }

  LocalVideoTrack? _localVideoTrack() {
    final lp = _room?.localParticipant;
    if (lp == null || !_camOn) return null;
    for (final pub in lp.videoTrackPublications) {
      if (!pub.muted && pub.track is LocalVideoTrack) {
        return pub.track as LocalVideoTrack;
      }
    }
    return null;
  }

  Future<void> _toggleMic() async {
    final lp = _room?.localParticipant;
    if (lp == null || _busyMic) return;
    _busyMic = true;
    try {
      final next = !_micOn;
      await lp.setMicrophoneEnabled(next);
      if (mounted) setState(() => _micOn = next);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, 'Microphone permission or device unavailable.',
            error: true);
      }
    } finally {
      _busyMic = false;
    }
  }

  Future<void> _toggleCamera() async {
    final lp = _room?.localParticipant;
    if (lp == null || _busyCam) return;
    _busyCam = true;
    try {
      final next = !_camOn;
      await lp.setCameraEnabled(next);
      if (mounted) setState(() => _camOn = next);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, 'Camera permission or device unavailable.',
            error: true);
      }
    } finally {
      _busyCam = false;
    }
  }

  Future<void> _flipCamera() async {
    final track = _localVideoTrack();
    if (track == null) return;
    final nextFront = !_frontCamera;
    try {
      await track.setCameraPosition(
        nextFront ? CameraPosition.front : CameraPosition.back,
      );
      if (mounted) setState(() => _frontCamera = nextFront);
    } catch (_) {}
  }

  Future<void> _toggleSpeaker() async {
    final room = _room;
    if (room == null) return;
    final next = !_speakerOn;
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(next);
      if (mounted) setState(() => _speakerOn = next);
    } catch (_) {}
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    // Dispose listener BEFORE disconnect so RoomDisconnectedEvent cannot double-pop.
    final l = _listener;
    _listener = null;
    await l?.dispose();
    final r = _room;
    _room = null;
    if (r != null) {
      await r.disconnect().catchError((_) {});
      await r.dispose().catchError((_) => false);
    }
    if (mounted) Navigator.of(context).pop();
  }

  String get _elapsedLabel {
    final m = (_elapsedSec ~/ 60).toString().padLeft(2, '0');
    final s = (_elapsedSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String get _statusText {
    if (_error != null) return _error!;
    if (_connecting) return 'Connecting to video room…';
    if (_reconnecting) return 'Reconnecting…';
    final hasRemote = (_room?.remoteParticipants.isNotEmpty ?? false);
    if (hasRemote) return 'Connected · Peer camera is off';
    if (_hadRemoteParticipant) return 'Other participant left the call';
    return 'Connected · Waiting for other participant to join…';
  }

  @override
  Widget build(BuildContext context) {
    final remoteTrack = _remoteVideoTrack();
    final localTrack = _localVideoTrack();

    return Scaffold(
      backgroundColor: const Color(0xFF071513),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (remoteTrack != null)
            VideoTrackRenderer(
              remoteTrack,
              fit: VideoViewFit.cover,
            )
          else
            Center(
              child: Padding(
                padding: const EdgeInsets.all(Space.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Avatar(
                      name: widget.peerName,
                      size: 108,
                      onDark: true,
                      initialsVariant: TypeVariant.display,
                    ),
                    const SizedBox(height: Space.lg),
                    AppText(
                      widget.peerName,
                      variant: TypeVariant.h2,
                      weight: AppFontWeight.bold,
                      color: Colors.white,
                      align: TextAlign.center,
                    ),
                    const SizedBox(height: Space.sm),
                    AppText(
                      _statusText,
                      variant: TypeVariant.small,
                      color: _error != null
                          ? const Color(0xFFFCA5A5)
                          : CareColors.brandFixed(200),
                      align: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),

          // Top status bar + Local PiP
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Color(0xFF34D399),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: AppText(
                                '${widget.peerName} · $_elapsedLabel',
                                variant: TypeVariant.small,
                                weight: AppFontWeight.bold,
                                color: Colors.white,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.card),
                      child: Container(
                        width: 104,
                        height: 144,
                        decoration: BoxDecoration(
                          color: const Color(0xFF142423),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                          borderRadius: BorderRadius.circular(Radii.card),
                        ),
                        child: localTrack != null
                            ? VideoTrackRenderer(
                                localTrack,
                                fit: VideoViewFit.cover,
                                mirrorMode: _frontCamera
                                    ? VideoViewMirrorMode.mirror
                                    : VideoViewMirrorMode.off,
                              )
                            : const Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.videoOff,
                                        color: Colors.white54, size: 22),
                                    SizedBox(height: 4),
                                    Text(
                                      'Cam Off',
                                      style: TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom controls dock
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    Space.lg, Space.md, Space.lg, Space.xl),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CallActionBtn(
                      icon: _micOn ? LucideIcons.mic : LucideIcons.micOff,
                      label: _micOn ? 'Mic' : 'Muted',
                      active: !_micOn,
                      onTap: _toggleMic,
                    ),
                    _CallActionBtn(
                      icon: _camOn ? LucideIcons.video : LucideIcons.videoOff,
                      label: _camOn ? 'Camera' : 'Cam Off',
                      active: !_camOn,
                      onTap: _toggleCamera,
                    ),
                    if (_camOn)
                      _CallActionBtn(
                        icon: LucideIcons.switchCamera,
                        label: 'Flip',
                        active: false,
                        onTap: _flipCamera,
                      ),
                    _CallActionBtn(
                      icon: _speakerOn
                          ? LucideIcons.volume2
                          : LucideIcons.volumeX,
                      label: _speakerOn ? 'Speaker' : 'Earpiece',
                      active: false,
                      onTap: _toggleSpeaker,
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: _leave,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: const BoxDecoration(
                              color: Color(0xFFDC2626),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(LucideIcons.phoneOff,
                                color: Colors.white, size: 24),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Leave',
                          style: TextStyle(
                            color: Color(0xFFFCA5A5),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CallActionBtn extends StatelessWidget {
  const _CallActionBtn({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0x55F43F5E)
                  : Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: active
                    ? const Color(0x88F43F5E)
                    : Colors.white.withValues(alpha: 0.2),
              ),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
