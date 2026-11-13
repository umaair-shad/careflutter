import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import 'chat_api.dart';

/// The outcome of asking for the microphone at the point of use.
enum MicAccess {
  granted,

  /// Declined this time — asking again is allowed.
  denied,

  /// Declined for good (or blocked by policy); only Settings can change it.
  blocked,
}

/// Captures a voice note to a temporary file and hands back the bytes ready
/// for the chunked upload.
///
/// AAC-LC in an MPEG-4 container (`.m4a`, `audio/mp4`): the server maps
/// `audio/*` onto `MessageType.voice`, and every Android/iOS device can both
/// record and play it.
class VoiceRecorder {
  final AudioRecorder _recorder = AudioRecorder();
  String? _path;
  bool _active = false;

  bool get isActive => _active;

  /// Asks for the microphone right before recording starts.
  Future<MicAccess> ensureMic() async {
    try {
      final status = await Permission.microphone.request();
      if (status.isGranted || status.isLimited) return MicAccess.granted;
      if (status.isPermanentlyDenied || status.isRestricted) {
        return MicAccess.blocked;
      }
      return MicAccess.denied;
    } catch (_) {
      return MicAccess.denied;
    }
  }

  /// Opens Android/iOS app settings so a blocked permission can be granted.
  Future<void> openSettings() => openAppSettings();

  /// Begins a take. Returns false when the platform refused to start (another
  /// app holding the mic, no input device, …).
  Future<bool> start() async {
    if (_active) return true;
    try {
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
          numChannels: 1,
          noiseSuppress: true,
          autoGain: true,
        ),
        path: path,
      );
      _path = path;
      _active = true;
      return true;
    } catch (_) {
      _active = false;
      await _cleanup();
      return false;
    }
  }

  /// Ends the take and reads it back. Returns null when nothing usable was
  /// captured; the temp file is always removed.
  Future<PickedMedia?> stop() async {
    if (!_active) return null;
    _active = false;
    try {
      final path = await _recorder.stop() ?? _path;
      if (path == null) return null;
      final file = File(path);
      if (!file.existsSync()) return null;
      final bytes = await file.readAsBytes();
      _path = null;
      try {
        await file.delete();
      } catch (_) {/* temp dir is cleaned by the OS anyway */}
      if (bytes.isEmpty) return null;
      return PickedMedia(
        bytes: bytes,
        filename: 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
        mimeType: 'audio/mp4',
      );
    } catch (_) {
      await _cleanup();
      return null;
    }
  }

  /// Throws the take away (slide-to-cancel / discard).
  Future<void> discard() async {
    _active = false;
    try {
      await _recorder.cancel();
    } catch (_) {/* nothing was running */}
    await _cleanup();
  }

  Future<void> dispose() async {
    _active = false;
    try {
      await _recorder.dispose();
    } catch (_) {/* already gone */}
    await _cleanup();
  }

  Future<void> _cleanup() async {
    final path = _path;
    _path = null;
    if (path == null) return;
    try {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    } catch (_) {/* best effort */}
  }
}
