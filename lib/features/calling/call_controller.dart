import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/realtime/realtime_service.dart';
import 'data/ice_api.dart';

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
    this.peerName,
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
  final String? peerName;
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
    String? peerName,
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
      peerName: peerName ?? this.peerName,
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
class CallController extends Notifier<CallState> {
  RTCPeerConnection? _pc;
  MediaStream? _localStream;

  /// Held purely to keep the inbound audio stream/track alive for the call's
  /// duration so the native layer keeps routing it; never read back.
  // ignore: unused_field
  MediaStream? _remoteStream;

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
  StreamSubscription<RealtimeEvent>? _sub;
  VoidCallback? _connListener;

  @override
  CallState build() {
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
      _sub?.cancel();
      if (_connListener != null) rt.connected.removeListener(_connListener!);
      _ticker?.cancel();
      _endedReset?.cancel();
      _disposeMedia();
    });

    return const CallState.idle();
  }

  RealtimeService get _rt => ref.read(realtimeServiceProvider);

  // ---- Outgoing -------------------------------------------------------------

  /// Places an audio call on [visitId]. Requests mic permission, captures audio,
  /// builds the peer connection, creates the offer and emits `call:invite`
  /// (the server resolves the callee from the visit — `calleeId` is omitted).
  Future<void> startCall(String visitId, {String? peerName}) async {
    if (state.phase != CallPhase.idle) return;

    if (!await _ensureMic()) {
      _flashEnded(CallEndReason.micPermission);
      return;
    }

    state = CallState(
      phase: CallPhase.outgoing,
      visitId: visitId,
      peerName: peerName,
    );

    try {
      await _openPeerConnection();
      final offer = await _pc!.createOffer({});
      await _pc!.setLocalDescription(offer);

      _rt.emit('call:invite', {
        'visitId': visitId,
        'callerName': ?peerName,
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

    state = state.copyWith(phase: CallPhase.connecting);

    try {
      await _openPeerConnection();
      await _pc!.setRemoteDescription(
        RTCSessionDescription(offer['sdp'] as String?, offer['type'] as String?),
      );
      _remoteDescriptionSet = true;
      _flushRemoteCandidates();

      final answer = await _pc!.createAnswer({});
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

  // ---- Signaling ------------------------------------------------------------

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
      case 'call:ended':
        if (_matchesActiveCall(data)) _teardown(reason: CallEndReason.ended);
      case 'call:rejected':
        if (_matchesActiveCall(data)) _teardown(reason: CallEndReason.declined);
      case 'call:missed':
        if (_matchesActiveCall(data)) _teardown(reason: CallEndReason.missed);
      case 'call:error':
        _onError(data);
    }
  }

  void _onIncoming(Map<String, dynamic> d) {
    final callId = d['callId'] as String?;
    if (callId == null) return;

    // Already in/placing a call: auto-decline the second caller (busy), exactly
    // as the web client does — there is no `busy` event in the protocol.
    if (state.phase != CallPhase.idle) {
      if (callId != state.callId) {
        _rt.emit('call:reject', {'callId': callId});
      }
      return;
    }

    _pendingOffer = _asMap(d['sdp']);
    _remoteDescriptionSet = false;
    state = CallState(
      phase: CallPhase.incoming,
      callId: callId,
      visitId: d['visitId'] as String?,
      peerName: d['callerName'] as String?,
    );
  }

  void _onOutgoing(Map<String, dynamic> d) {
    if (state.phase != CallPhase.outgoing) return;
    final callId = d['callId'] as String?;
    if (callId == null) return;
    state = state.copyWith(callId: callId);
    _flushLocalCandidates();
  }

  Future<void> _onAnswered(Map<String, dynamic> d) async {
    if (!_matchesActiveCall(d) || _pc == null) return;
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

  Future<void> _openPeerConnection() async {
    final iceServers = await ref.read(iceApiProvider).getIceServers();
    final pc = await createPeerConnection({
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
    });

    final stream = await navigator.mediaDevices
        .getUserMedia({'audio': true, 'video': false});
    _localStream = stream;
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

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        // Holding the remote stream keeps the inbound audio track alive; on
        // mobile the native layer routes it to the earpiece/speaker — no
        // renderer is needed for an audio-only call.
        _remoteStream = event.streams.first;
      }
    };

    pc.onConnectionState = (connState) {
      switch (connState) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _goActive();
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          if (state.phase != CallPhase.idle &&
              state.phase != CallPhase.ended) {
            _teardown(reason: CallEndReason.ended);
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

  // ---- Teardown -------------------------------------------------------------

  void _teardown({required CallEndReason reason}) {
    _ticker?.cancel();
    _ticker = null;
    _disposeMedia();
    _pendingOffer = null;
    _pendingLocalCandidates.clear();
    _pendingRemoteCandidates.clear();
    _remoteDescriptionSet = false;

    if (state.phase == CallPhase.idle) return;
    state = CallState(phase: CallPhase.ended, endReason: reason);

    // Auto-dismiss the "ended" card shortly after.
    _endedReset?.cancel();
    _endedReset = Timer(const Duration(milliseconds: 1400), () {
      if (state.phase == CallPhase.ended) state = const CallState.idle();
    });
  }

  /// Ends before a call id exists (e.g. permission denied) with a brief reason.
  void _flashEnded(CallEndReason reason) {
    state = CallState(phase: CallPhase.ended, endReason: reason);
    _endedReset?.cancel();
    _endedReset = Timer(const Duration(milliseconds: 1600), () {
      if (state.phase == CallPhase.ended) state = const CallState.idle();
    });
  }

  void _disposeMedia() {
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
}

/// The single app-wide call controller. Kept alive (not auto-disposed) so it can
/// receive `call:incoming` anywhere in the app and back the global overlay.
final callControllerProvider =
    NotifierProvider<CallController, CallState>(CallController.new);
