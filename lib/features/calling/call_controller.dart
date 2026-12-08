import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/push/local_notifications.dart';
import '../../core/realtime/realtime_service.dart';
import 'data/ice_api.dart';

// Timings mirror the web client's call engine (`call-context.tsx`): 40s for the
// call:outgoing ack, the server's 60s ring window + 5s grace, 65s for an
// unanswered incoming call and 8s for a transient reconnect / app-background
// grace. The longer ring window gives a delayed FCM wake-up time to arrive.
const _ringAckTimeout = Duration(seconds: 40);
const _defaultRingSeconds = 60;
const _ringGrace = Duration(seconds: 5);
const _incomingTimeout = Duration(seconds: 65);
const _reconnectGrace = Duration(seconds: 8);
const _backgroundEndGrace = Duration(seconds: 8);

/// The lifecycle of the single active voice call.
///
/// ```
///                 startCall()                 call:answered / connected
///   idle ─────────────────────► outgoing ───────────────────────► active
///     ▲                            │  │                              │
///     │        call:incoming       │  └── call:rejected/missed ──┐   │
///     ├──────────────────────── incoming ── reject() ───────┐    │   │
///     │                            │ accept()               │    │   │
///     │                            ▼                        ▼    ▼   ▼
///     │                       connecting ───(connected)──► active    │
///     │                                                        │     │
///     └────────────── ended ◄── teardown (hangUp / call:ended / error / fail)
/// ```
enum CallPhase {
  /// No call in progress.
  idle,

  /// We placed a call and are waiting for the callee to pick up (ringing).
  outgoing,

  /// A call is ringing in from the other party (offer held, not yet answered).
  incoming,

  /// SDP exchanged; the peer connection is negotiating / ICE connecting.
  connecting,

  /// Media is flowing — the call is live.
  active,

  /// The call just finished (hung up, rejected, missed, failed). Transient; the
  /// controller resets to [idle] shortly after.
  ended,
}

/// Why a call ended, shown briefly on the end-of-call status line. The
/// controller stays logic-only and never holds display text; the UI layer maps
/// each reason to localized copy.
enum CallEndReason {
  /// Hung up locally, or the peer ended the call normally.
  ended,

  /// Declined by either party.
  declined,

  /// The callee never answered (ringing timed out).
  missed,

  /// The callee has no reachable device right now.
  calleeOffline,

  /// The ring window elapsed without an answer.
  ringTimeout,

  /// A media / negotiation error, or the call otherwise failed.
  failed,

  /// Microphone permission was denied before the call could start.
  micPermission,
}

/// Immutable snapshot of the current call for the UI.
@immutable
class CallState {
  const CallState({
    required this.phase,
    this.callId,
    this.visitId,
    this.teleconsultationId,
    this.peerName,
    this.peerPhotoUrl,
    this.video = false,
    this.cameraOff = false,
    this.remoteCameraOff = false,
    this.hasLocalVideo = false,
    this.hasRemoteVideo = false,
    this.ringing = false,
    this.calleeOnline = false,
    this.reconnecting = false,
    this.muted = false,
    this.speakerOn = false,
    this.startedAt,
    this.elapsedSeconds = 0,
    this.endReason,
  });

  const CallState.idle() : this(phase: CallPhase.idle);

  final CallPhase phase;
  final String? callId;
  final String? visitId;
  final String? teleconsultationId;
  final String? peerName;
  final String? peerPhotoUrl;
  final bool video;
  final bool cameraOff;
  final bool remoteCameraOff;
  final bool hasLocalVideo;
  final bool hasRemoteVideo;

  /// Caller side: the server acknowledged the invite and confirmed the callee
  /// is online and ringing. Drives the "ringing / waiting for answer" state.
  final bool ringing;

  /// Caller side: whether the callee had a live socket when the invite was sent.
  /// When false the backend still sent a push, so the UI must not claim the
  /// callee is "waiting" on a screen that never opened.
  final bool calleeOnline;

  /// WebRTC dropped temporarily; the overlay shows "Reconnecting…".
  final bool reconnecting;
  final bool muted;
  final bool speakerOn;

  /// When the call went [CallPhase.active] — drives the call timer.
  final DateTime? startedAt;

  /// Live seconds since [startedAt], updated by a 1s ticker while active.
  final int elapsedSeconds;

  /// Why the call ended, shown briefly when a call finishes. Mapped to
  /// localized text in the UI layer.
  final CallEndReason? endReason;

  bool get isActive => phase == CallPhase.active;
  bool get isIncoming => phase == CallPhase.incoming;
  bool get isOngoing =>
      phase == CallPhase.outgoing ||
      phase == CallPhase.connecting ||
      phase == CallPhase.active;

  /// `mm:ss` elapsed, for the active-call status line.
  String get elapsedLabel {
    final m = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  CallState copyWith({
    CallPhase? phase,
    String? callId,
    String? visitId,
    String? teleconsultationId,
    String? peerName,
    String? peerPhotoUrl,
    bool? video,
    bool? cameraOff,
    bool? remoteCameraOff,
    bool? hasLocalVideo,
    bool? hasRemoteVideo,
    bool? ringing,
    bool? calleeOnline,
    bool? reconnecting,
    bool? muted,
    bool? speakerOn,
    DateTime? startedAt,
    int? elapsedSeconds,
    CallEndReason? endReason,
  }) {
    return CallState(
      phase: phase ?? this.phase,
      callId: callId ?? this.callId,
      visitId: visitId ?? this.visitId,
      teleconsultationId: teleconsultationId ?? this.teleconsultationId,
      peerName: peerName ?? this.peerName,
      peerPhotoUrl: peerPhotoUrl ?? this.peerPhotoUrl,
      video: video ?? this.video,
      cameraOff: cameraOff ?? this.cameraOff,
      remoteCameraOff: remoteCameraOff ?? this.remoteCameraOff,
      hasLocalVideo: hasLocalVideo ?? this.hasLocalVideo,
      hasRemoteVideo: hasRemoteVideo ?? this.hasRemoteVideo,
      ringing: ringing ?? this.ringing,
      calleeOnline: calleeOnline ?? this.calleeOnline,
      reconnecting: reconnecting ?? this.reconnecting,
      muted: muted ?? this.muted,
      speakerOn: speakerOn ?? this.speakerOn,
      startedAt: startedAt ?? this.startedAt,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      endReason: endReason ?? this.endReason,
    );
  }
}

/// Drives one audio-only WebRTC voice call over the socket signaling gateway
/// (`docs/p4-contracts.md` §3). Owns a single [RTCPeerConnection] plus the local
/// mic [MediaStream], relays SDP/ICE through [RealtimeService], and exposes a
/// [CallState] for the global call overlay.
///
/// Audio only: `getUserMedia({audio:true, video:false})`, so the offer SDP has
/// no `m=video` line — there is no protocol video flag (§3c).
class CallController extends Notifier<CallState> with WidgetsBindingObserver {
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();
  bool _renderersReady = false;

  /// Offer held from a `call:incoming` until the user accepts.
  Map<String, dynamic>? _pendingOffer;

  /// Local ICE candidates produced before we learned the `callId` (outgoing
  /// invite is acked asynchronously via `call:outgoing`).
  final List<RTCIceCandidate> _pendingLocalCandidates = [];

  /// Remote ICE candidates that arrived before the peer connection had its
  /// remote description set.
  final List<RTCIceCandidate> _pendingRemoteCandidates = [];

  bool _remoteDescriptionSet = false;
  Timer? _ticker;
  Timer? _endedReset;

  /// Ring/ack safety nets (see the web client's `armRingTimer`).
  Timer? _ringTimer;

  /// How long a transient ICE drop may last before we give up.
  Timer? _reconnectTimer;

  /// Grace after the app is backgrounded before a call is released, so a quick
  /// app switch (or a route rebuild) does not drop a live call.
  Timer? _backgroundTimer;

  StreamSubscription<RealtimeEvent>? _sub;
  VoidCallback? _connListener;
  bool _observerAdded = false;

  @override
  CallState build() {
    // App-level lifecycle (not screen-level): a route rebuild never reaches
    // this observer, so an active call survives navigation. Guard against a
    // provider rebuild adding the same observer/stream listener twice.
    if (!_observerAdded) {
      WidgetsBinding.instance.addObserver(this);
      _observerAdded = true;
    }
    _sub?.cancel();
    if (_connListener != null) {
      ref.read(realtimeServiceProvider).connected.removeListener(_connListener!);
    }
    final rt = ref.read(realtimeServiceProvider);
    _sub = rt.events.listen(_onEvent);

    // Ask the server for any call already ringing for us whenever the socket
    // (re)connects — mirrors the web client emitting `call:sync` on connect.
    void onConn() {
      if (rt.connected.value) rt.emit('call:sync');
    }

    _connListener = onConn;
    rt.connected.addListener(onConn);
    if (rt.connected.value) rt.emit('call:sync');

    ref.onDispose(() {
      if (_observerAdded) {
        WidgetsBinding.instance.removeObserver(this);
        _observerAdded = false;
      }
      _sub?.cancel();
      if (_connListener != null) rt.connected.removeListener(_connListener!);
      _ticker?.cancel();
      _endedReset?.cancel();
      _cancelCallTimers();
      _backgroundTimer?.cancel();
      _disposeMedia();
      if (_renderersReady) {
        localRenderer.dispose();
        remoteRenderer.dispose();
        _renderersReady = false;
      }
    });

    return const CallState.idle();
  }

  RealtimeService get _rt => ref.read(realtimeServiceProvider);

  /// Asks the gateway for a call still ringing for this user. Used when an
  /// "incoming call" push arrives while the socket is already connected (the
  /// controller also syncs automatically on every (re)connect).
  void requestCallSync() => _rt.emit('call:sync');

  // ---- Outgoing -------------------------------------------------------------

  /// Places an audio call on [visitId]. Requests mic permission, captures audio,
  /// builds the peer connection, creates the offer and emits `call:invite`
  /// (the server resolves the callee from the visit — `calleeId` is omitted).
  Future<void> startCall(String visitId, {String? peerName, String? peerPhotoUrl}) async {
    await _startCallInternal(
      visitId: visitId,
      peerName: peerName,
      peerPhotoUrl: peerPhotoUrl,
      video: false,
    );
  }

  /// Places a WebRTC video (or audio) call for a Doctor Teleconsultation.
  /// Mirrors web `call-context.tsx` `startCall({ teleconsultationId, calleeId, video: true })`.
  Future<void> startTeleconsultCall({
    required String teleconsultationId,
    String? calleeId,
    String? peerName,
    String? peerPhotoUrl,
    bool video = true,
  }) async {
    await _startCallInternal(
      teleconsultationId: teleconsultationId,
      calleeId: calleeId,
      peerName: peerName,
      peerPhotoUrl: peerPhotoUrl,
      video: video,
    );
  }

  Future<void> _startCallInternal({
    String? visitId,
    String? teleconsultationId,
    String? calleeId,
    String? peerName,
    String? peerPhotoUrl,
    required bool video,
  }) async {
    if (state.phase != CallPhase.idle) return;

    if (!await _ensureMic()) {
      _flashEnded(CallEndReason.micPermission);
      return;
    }
    var useVideo = video;
    if (useVideo) {
      final camOk = await _ensureCamera();
      if (!camOk) useVideo = false;
    }

    state = CallState(
      phase: CallPhase.outgoing,
      visitId: visitId,
      teleconsultationId: teleconsultationId,
      peerName: peerName,
      peerPhotoUrl: peerPhotoUrl,
      video: useVideo,
      speakerOn: useVideo,
    );

    _armRingTimer(_ringAckTimeout, _onRingTimedOut);

    try {
      await _openPeerConnection(video: useVideo);
      final offer = await _pc!.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': useVideo,
      });
      await _pc!.setLocalDescription(offer);

      _rt.emit('call:invite', {
        'visitId': ?visitId,
        'teleconsultationId': ?teleconsultationId,
        'calleeId': ?calleeId,
        'video': useVideo,
        'sdp': offer.toMap(),
      });
    } catch (e) {
      debugPrint('[call] startCall failed: $e');
      _teardown(reason: CallEndReason.failed);
    }
  }

  // ---- Incoming -------------------------------------------------------------

  /// Accepts the ringing call: captures audio, applies the held offer, creates
  /// the answer and emits `call:answer`.
  Future<void> accept() async {
    if (state.phase != CallPhase.incoming) return;
    final callId = state.callId;
    final offer = _pendingOffer;
    if (callId == null || offer == null) return;

    if (!await _ensureMic()) {
      reject();
      return;
    }
    var useVideo = state.video;
    if (useVideo) {
      final camOk = await _ensureCamera();
      if (!camOk) useVideo = false;
    }

    state = state.copyWith(
      phase: CallPhase.connecting,
      video: useVideo,
      speakerOn: useVideo ? true : state.speakerOn,
    );

    try {
      await _openPeerConnection(video: useVideo);
      await _pc!.setRemoteDescription(
        RTCSessionDescription(offer['sdp'] as String?, offer['type'] as String?),
      );
      _remoteDescriptionSet = true;
      _flushRemoteCandidates();

      final answer = await _pc!.createAnswer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': useVideo,
      });
      await _pc!.setLocalDescription(answer);

      _rt.emit('call:answer', {'callId': callId, 'sdp': answer.toMap()});
      _pendingOffer = null;
    } catch (e) {
      debugPrint('[call] accept failed: $e');
      _teardown(reason: CallEndReason.failed);
    }
  }

  /// Declines the ringing call → `call:reject`.
  void reject() {
    final callId = state.callId;
    if (callId != null) _rt.emit('call:reject', {'callId': callId});
    _teardown(reason: CallEndReason.declined);
  }

  // ---- In-call controls -----------------------------------------------------

  /// Hangs up the active/outgoing call → `call:end`.
  void hangUp() {
    final callId = state.callId;
    if (callId != null) _rt.emit('call:end', {'callId': callId});
    _teardown(reason: CallEndReason.ended);
  }

  /// Mutes/unmutes the local mic by toggling the audio track's `enabled` flag.
  void toggleMute() {
    final stream = _localStream;
    if (stream == null) return;
    final next = !state.muted;
    for (final track in stream.getAudioTracks()) {
      track.enabled = !next;
    }
    state = state.copyWith(muted: next);
  }

  /// Routes audio to the loudspeaker (or back to the earpiece).
  Future<void> toggleSpeaker() async {
    final next = !state.speakerOn;
    try {
      await Helper.setSpeakerphoneOn(next);
      state = state.copyWith(speakerOn: next);
    } catch (e) {
      debugPrint('[call] setSpeakerphoneOn failed: $e');
    }
  }

  /// Toggles the local camera on/off during a video call, stopping & releasing
  /// the hardware video track when off and notifying the remote peer.
  Future<void> toggleCamera() async {
    if (!state.video) return;
    final nextOff = !state.cameraOff;
    final pc = _pc;
    final stream = _localStream;

    if (nextOff) {
      if (pc != null) {
        final senders = await pc.getSenders();
        for (final s in senders) {
          if (s.track?.kind == 'video') {
            await s.replaceTrack(null);
          }
        }
      }
      if (stream != null) {
        for (final track in List<MediaStreamTrack>.from(stream.getVideoTracks())) {
          track.enabled = false;
          await track.stop();
          await stream.removeTrack(track);
        }
      }
      if (_renderersReady) localRenderer.srcObject = null;
      state = state.copyWith(cameraOff: true, hasLocalVideo: false);
      if (state.callId != null) {
        _rt.emit('call:media-state', {'callId': state.callId, 'cameraOff': true});
      }
      return;
    }

    try {
      final camStream = await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {
          'facingMode': 'user',
          'width': {'ideal': 640},
          'height': {'ideal': 480},
        },
      });
      final newTracks = camStream.getVideoTracks();
      if (newTracks.isEmpty) return;
      final newTrack = newTracks.first;
      if (stream != null) {
        await stream.addTrack(newTrack);
      } else {
        _localStream = camStream;
      }
      if (pc != null) {
        final senders = await pc.getSenders();
        RTCRtpSender? videoSender;
        for (final s in senders) {
          if (s.track == null || s.track?.kind == 'video') {
            videoSender = s;
            break;
          }
        }
        if (videoSender != null) {
          await videoSender.replaceTrack(newTrack);
        } else {
          await pc.addTrack(newTrack, _localStream!);
        }
      }
      if (_renderersReady) localRenderer.srcObject = _localStream;
      state = state.copyWith(cameraOff: false, hasLocalVideo: true);
      if (state.callId != null) {
        _rt.emit('call:media-state', {'callId': state.callId, 'cameraOff': false});
      }
    } catch (e) {
      debugPrint('[call] toggleCamera on failed: $e');
    }
  }

  /// Flips between front and rear camera during a video call.
  Future<void> switchCamera() async {
    final stream = _localStream;
    if (stream == null || !state.video) return;
    final tracks = stream.getVideoTracks();
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
    } catch (e) {
      debugPrint('[call] switchCamera failed: $e');
    }
  }

  // ---- Signaling ------------------------------------------------------------

  /// A background isolate can post the ringing notification before this UI
  /// knows about the call. Clear it by id on every end signal, even when the
  /// call is not active here (answered/rejected on another device).
  void _clearCallNotification(Map<String, dynamic> data) {
    final id = data['callId']?.toString();
    if (id != null) unawaited(cancelIncomingCallNotification(id));
  }

  void _onEvent(RealtimeEvent e) {
    if (!e.event.startsWith('call:')) return;
    final data = e.data is Map
        ? Map<String, dynamic>.from(e.data as Map)
        : const <String, dynamic>{};

    switch (e.event) {
      case 'call:incoming':
        _onIncoming(data);
      case 'call:outgoing':
        _onOutgoing(data);
      case 'call:answered':
        _onAnswered(data);
      case 'call:ice-candidate':
        _onRemoteCandidate(data);
      case 'call:media-state':
        if (_matchesActiveCall(data) && data['cameraOff'] is bool) {
          state = state.copyWith(remoteCameraOff: data['cameraOff'] as bool);
        }
      case 'call:ended':
        _clearCallNotification(data);
        if (_matchesActiveCall(data)) _teardown(reason: CallEndReason.ended);
      case 'call:rejected':
        _clearCallNotification(data);
        if (_matchesActiveCall(data)) _teardown(reason: CallEndReason.declined);
      case 'call:missed':
        _clearCallNotification(data);
        if (_matchesActiveCall(data)) _teardown(reason: CallEndReason.missed);
      case 'call:error':
        _onError(data);
    }
  }

  void _onIncoming(Map<String, dynamic> d) {
    final callId = d['callId'] as String?;
    if (callId == null) return;

    // `call:sync`, FCM replay and multi-device fan-out can re-deliver the SAME
    // call while we are ringing, connecting, active or in the brief `ended`
    // state. Rejecting that would mark our own answered call REJECTED on the
    // server and bounce it back to the caller ("call aayi, wapas chali gayi").
    if (callId == state.callId) return;

    // `ended` is only a transient UI status — a new call arriving just after
    // the previous one finished must ring, not be auto-declined as busy.
    final busy = state.phase != CallPhase.idle && state.phase != CallPhase.ended;
    if (busy) {
      _rt.emit('call:reject', {'callId': callId});
      return;
    }

    _pendingOffer = _asMap(d['sdp']);
    final sdpText = _pendingOffer?['sdp'] as String? ?? '';
    final isVideo = d['video'] == true ||
        d['teleconsultationId'] != null ||
        sdpText.contains('m=video');
    _remoteDescriptionSet = false;
    state = CallState(
      phase: CallPhase.incoming,
      callId: callId,
      visitId: d['visitId'] as String?,
      teleconsultationId: d['teleconsultationId'] as String?,
      peerName: d['callerName'] as String?,
      peerPhotoUrl: d['callerPhotoUrl'] as String?,
      video: isVideo,
    );
    // Safety net if call:missed/ended never reaches this device.
    _armRingTimer(_incomingTimeout, _onIncomingTimedOut);
  }

  void _onOutgoing(Map<String, dynamic> d) {
    final callId = d['callId'] as String?;
    if (callId == null) return;

    // The caller hung up before the server acknowledged the invite.
    if (state.phase != CallPhase.outgoing) {
      _rt.emit('call:end', {'callId': callId});
      return;
    }

    _ringTimer?.cancel();
    _ringTimer = null;
    state = state.copyWith(callId: callId);
    _flushLocalCandidates();

    // `calleeOnline: false` only means no socket is open right now — the
    // backend parks the invite and sends a push, so keep ringing. Tell the UI
    // honestly that the push was delivered instead of "waiting for answer".
    final online = d['calleeOnline'] == true;
    state = state.copyWith(ringing: true, calleeOnline: online);
    final ringSeconds = (d['ringSeconds'] as num?)?.toInt() ?? _defaultRingSeconds;
    final window = Duration(seconds: ringSeconds > 0 ? ringSeconds : _defaultRingSeconds);
    _armRingTimer(window + _ringGrace, _onRingTimedOut);
  }

  Future<void> _onAnswered(Map<String, dynamic> d) async {
    if (!_matchesActiveCall(d) || _pc == null) return;
    _ringTimer?.cancel();
    _ringTimer = null;
    final sdp = _asMap(d['sdp']);
    if (sdp == null) return;
    try {
      await _pc!.setRemoteDescription(
        RTCSessionDescription(sdp['sdp'] as String?, sdp['type'] as String?),
      );
      _remoteDescriptionSet = true;
      _flushRemoteCandidates();
      if (state.phase == CallPhase.outgoing) {
        state = state.copyWith(phase: CallPhase.connecting);
      }
    } catch (e) {
      debugPrint('[call] setRemoteDescription(answer) failed: $e');
      _teardown(reason: CallEndReason.failed);
    }
  }

  void _onRemoteCandidate(Map<String, dynamic> d) {
    if (!_matchesActiveCall(d)) return;
    final map = _asMap(d['candidate']);
    if (map == null) return;
    final candidate = RTCIceCandidate(
      map['candidate'] as String?,
      map['sdpMid'] as String?,
      (map['sdpMLineIndex'] as num?)?.toInt(),
    );
    if (_pc != null && _remoteDescriptionSet) {
      _pc!.addCandidate(candidate);
    } else {
      _pendingRemoteCandidates.add(candidate);
    }
  }

  void _onError(Map<String, dynamic> d) {
    final msg = d['message'] as String?;
    debugPrint('[call] call:error: $msg');
    if (state.phase != CallPhase.idle) {
      _teardown(reason: CallEndReason.failed);
    }
  }

  // ---- Peer connection ------------------------------------------------------

  Future<void> _ensureRenderers() async {
    if (_renderersReady) return;
    await localRenderer.initialize();
    await remoteRenderer.initialize();
    _renderersReady = true;
  }

  Future<void> _openPeerConnection({required bool video}) async {
    if (video) {
      await _ensureRenderers();
      try {
        await Helper.setSpeakerphoneOn(true);
      } catch (_) {}
    }
    final iceServers = await ref.read(iceApiProvider).getIceServers();
    final pc = await createPeerConnection({
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
    });

    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': video
          ? {
              'facingMode': 'user',
              'width': {'ideal': 640},
              'height': {'ideal': 480},
            }
          : false,
    });
    _localStream = stream;
    if (video && _renderersReady) {
      localRenderer.srcObject = stream;
      state = state.copyWith(
        hasLocalVideo: stream.getVideoTracks().isNotEmpty,
      );
    }
    for (final track in stream.getTracks()) {
      await pc.addTrack(track, stream);
    }

    pc.onIceCandidate = (candidate) {
      final callId = state.callId;
      if (callId != null) {
        _rt.emit('call:ice-candidate', {
          'callId': callId,
          'candidate': candidate.toMap(),
        });
      } else {
        _pendingLocalCandidates.add(candidate);
      }
    };

    pc.onTrack = (event) async {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
      } else {
        _remoteStream ??= await createLocalMediaStream('remote');
        await _remoteStream!.addTrack(event.track);
      }
      if (_renderersReady && state.video) {
        remoteRenderer.srcObject = _remoteStream;
      }
      if (event.track.kind == 'video' ||
          (_remoteStream?.getVideoTracks().isNotEmpty ?? false)) {
        state = state.copyWith(hasRemoteVideo: true);
      }
    };

    pc.onConnectionState = (connState) {
      switch (connState) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _reconnectTimer?.cancel();
          _reconnectTimer = null;
          if (state.reconnecting) {
            state = state.copyWith(reconnecting: false);
          }
          _goActive();
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          // Temporary packet/signal drop: allow the same recovery window as web.
          if (state.phase == CallPhase.active ||
              state.phase == CallPhase.connecting) {
            _armReconnectTimer();
          }
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          if (state.phase != CallPhase.idle &&
              state.phase != CallPhase.ended) {
            _endSignaledCall();
            _teardown(reason: CallEndReason.failed);
          }
        default:
          break;
      }
    };

    _pc = pc;
  }

  void _goActive() {
    if (state.phase == CallPhase.active) return;
    final startedAt = DateTime.now();
    state = state.copyWith(
      phase: CallPhase.active,
      startedAt: startedAt,
      elapsedSeconds: 0,
    );
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final start = state.startedAt;
      if (start == null || state.phase != CallPhase.active) return;
      state = state.copyWith(
        elapsedSeconds: DateTime.now().difference(start).inSeconds,
      );
    });
  }

  // ---- Candidate flushing ---------------------------------------------------

  void _flushLocalCandidates() {
    final callId = state.callId;
    if (callId == null) return;
    for (final c in _pendingLocalCandidates) {
      _rt.emit('call:ice-candidate', {'callId': callId, 'candidate': c.toMap()});
    }
    _pendingLocalCandidates.clear();
  }

  void _flushRemoteCandidates() {
    final pc = _pc;
    if (pc == null) return;
    for (final c in _pendingRemoteCandidates) {
      pc.addCandidate(c);
    }
    _pendingRemoteCandidates.clear();
  }

  // ---- Timers & lifecycle ---------------------------------------------------

  /// Re-arms the single ring timer; only the first terminal event wins.
  void _armRingTimer(Duration duration, void Function() onTimeout) {
    _ringTimer?.cancel();
    _ringTimer = Timer(duration, () {
      _ringTimer = null;
      onTimeout();
    });
  }

  void _cancelCallTimers() {
    _ringTimer?.cancel();
    _ringTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  /// Caller gave up waiting: tell the server too, then show "No answer".
  void _onRingTimedOut() {
    if (state.phase != CallPhase.outgoing) return;
    _endSignaledCall();
    _teardown(reason: CallEndReason.ringTimeout);
  }

  void _onIncomingTimedOut() {
    if (state.phase != CallPhase.incoming) return;
    _teardown(reason: CallEndReason.missed);
  }

  void _armReconnectTimer() {
    if (_reconnectTimer != null) return;
    state = state.copyWith(reconnecting: true);
    _reconnectTimer = Timer(_reconnectGrace, () {
      _reconnectTimer = null;
      if (state.phase != CallPhase.active &&
          state.phase != CallPhase.connecting) {
        return;
      }
      _endSignaledCall();
      _teardown(reason: CallEndReason.failed);
    });
  }

  /// Emits `call:end` only when the server already knows this call.
  void _endSignaledCall() {
    final callId = state.callId;
    if (callId != null) _rt.emit('call:end', {'callId': callId});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.resumed:
        // A quick app switch must not kill a call.
        _backgroundTimer?.cancel();
        _backgroundTimer = null;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        if (this.state.isOngoing && _backgroundTimer == null) {
          _backgroundTimer = Timer(_backgroundEndGrace, () {
            _backgroundTimer = null;
            if (!this.state.isOngoing) return;
            _endSignaledCall();
            _teardown(reason: CallEndReason.ended);
          });
        }
      case AppLifecycleState.detached:
        // Mirrors the web client's beforeunload cleanup.
        _backgroundTimer?.cancel();
        _backgroundTimer = null;
        if (this.state.isOngoing) {
          _endSignaledCall();
          _teardown(reason: CallEndReason.ended);
        }
      case AppLifecycleState.inactive:
        break;
    }
  }

  // ---- Teardown -------------------------------------------------------------

  void _teardown({required CallEndReason reason}) {
    _ticker?.cancel();
    _ticker = null;
    _cancelCallTimers();
    _backgroundTimer?.cancel();
    _backgroundTimer = null;
    _disposeMedia();
    _pendingOffer = null;
    _pendingLocalCandidates.clear();
    _pendingRemoteCandidates.clear();
    _remoteDescriptionSet = false;

    if (state.phase == CallPhase.idle || state.phase == CallPhase.ended) return;
    // Patch the existing state so the caller's name/photo and call id survive
    // the brief "ended" card (and the notification teardown can find the id).
    state = state.copyWith(phase: CallPhase.ended, endReason: reason);

    // Auto-dismiss the "ended" card shortly after.
    _endedReset?.cancel();
    _endedReset = Timer(const Duration(milliseconds: 1400), () {
      if (state.phase == CallPhase.ended) state = const CallState.idle();
    });
  }

  /// Ends before a call id exists (e.g. permission denied) with a brief reason.
  void _flashEnded(CallEndReason reason) {
    // Patch the existing state so the caller's name/photo and call id survive
    // the brief "ended" card (and the notification teardown can find the id).
    state = state.copyWith(phase: CallPhase.ended, endReason: reason);
    _endedReset?.cancel();
    _endedReset = Timer(const Duration(milliseconds: 1600), () {
      if (state.phase == CallPhase.ended) state = const CallState.idle();
    });
  }

  void _disposeMedia() {
    if (_renderersReady) {
      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
    }
    final local = _localStream;
    if (local != null) {
      for (final track in local.getTracks()) {
        track.stop();
      }
      local.dispose();
      _localStream = null;
    }
    _remoteStream = null;
    final pc = _pc;
    if (pc != null) {
      pc.close();
      pc.dispose();
      _pc = null;
    }
  }

  // ---- Helpers --------------------------------------------------------------

  bool _matchesActiveCall(Map<String, dynamic> d) {
    final id = d['callId'] as String?;
    // Accept when we don't yet have a callId (outgoing, pre-ack) or it matches.
    return id == null || state.callId == null || id == state.callId;
  }

  Map<String, dynamic>? _asMap(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : null;

  Future<bool> _ensureMic() async {
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<bool> _ensureCamera() async {
    final status = await Permission.camera.request();
    return status.isGranted;
  }
}

/// The single app-wide call controller. Kept alive (not auto-disposed) so it can
/// receive `call:incoming` anywhere in the app and back the global overlay.
final callControllerProvider =
    NotifierProvider<CallController, CallState>(CallController.new);
