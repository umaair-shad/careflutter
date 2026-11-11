import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_error.dart';
import '../../../core/session/session_providers.dart';

/// Fetches the WebRTC ICE server list from the realtime module. The response is
/// passed straight into the `RTCPeerConnection` config (`docs/p4-contracts.md`
/// §3d: `{ iceServers: [{ urls, username?, credential? }] }`). Always returns at
/// least a STUN server; TURN is included only when the backend has it configured.
class IceApi {
  IceApi(this._dio);
  final Dio _dio;

  /// GET /realtime/ice-servers → the raw `iceServers` array, ready to drop into
  /// `createPeerConnection({'iceServers': ...})`. On any failure, falls back to a
  /// public STUN server so a call can still attempt to connect.
  Future<List<Map<String, dynamic>>> getIceServers() async {
    try {
      final res =
          await _dio.get<Map<String, dynamic>>('/realtime/ice-servers');
      final list = (res.data?['iceServers'] as List?) ?? const [];
      final servers = list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
      if (servers.isNotEmpty) return servers;
      return _fallback;
    } on DioException {
      // Non-fatal: a STUN-only fallback still lets most P2P calls connect.
      return _fallback;
    }
  }

  static const List<Map<String, dynamic>> _fallback = [
    {
      'urls': ['stun:stun.l.google.com:19302'],
    },
  ];
}

/// [IceApi] bound to the active role's token-refreshing Dio (base URL already
/// ends in `/api/v1`), matching the chat/visit clients.
final iceApiProvider =
    Provider<IceApi>((ref) => IceApi(ref.watch(activeDioProvider)));

/// Re-export so callers can reference the network error message without a deep
/// import when surfacing ICE failures.
const String kIceErrorMessage = kNetworkErrorMessage;
