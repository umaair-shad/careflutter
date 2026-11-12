import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../config/env.dart';
import '../session/session_providers.dart';

/// A single Socket.IO connection to the realtime gateway, authenticated with
/// the active role's JWT access token via `handshake.auth.token`. One instance
/// per signed-in session; shared by chat, calling and visit-ETA features.
///
/// The gateway runs on the default namespace/path at [Env.apiOrigin] (the API
/// base minus `/api/v1`). Server emits `ready` on success and
/// `auth.error` / `auth.expired` on token problems.
class RealtimeService {
  RealtimeService(this._ref);
  final Ref _ref;

  io.Socket? _socket;
  bool _ready = false;

  /// Broadcast of every server event as (event, data) so feature controllers
  /// can filter the ones they care about (`entity.updated`, `visit.location`,
  /// `call:*`, `chat:typing`, `message.reaction`, `notification.*`).
  final _events = StreamController<RealtimeEvent>.broadcast();
  Stream<RealtimeEvent> get events => _events.stream;

  final _connected = ValueNotifier<bool>(false);
  ValueListenable<bool> get connected => _connected;

  /// Connects using the current access token, if signed in. Idempotent.
  void connect() {
    if (_socket != null) return;
    final token = _ref.read(activeSessionStoreProvider)?.get()?.accessToken;
    if (token == null) return;

    final builder = io.OptionBuilder()
        .setTransports(['websocket'])
        .disableAutoConnect()
        .setAuth({'token': token})
        .enableReconnection();
    // The gateway's access gate wants the shared key as a query param.
    if (Env.apiAccessKey.isNotEmpty) {
      builder.setQuery({'apiKey': Env.apiAccessKey});
    }
    final socket = io.io(Env.apiOrigin, builder.build());

    socket.onConnect((_) => debugPrint('[rt] connected'));
    socket.on('ready', (_) {
      _ready = true;
      _connected.value = true;
    });
    socket.on('auth.error', (d) {
      debugPrint('[rt] auth.error: $d');
      _connected.value = false;
    });
    socket.on('auth.expired', (_) {
      // Token lapsed; drop and let the next connect() pick up a refreshed one.
      _connected.value = false;
      _reconnectWithFreshToken();
    });
    socket.onDisconnect((_) => _connected.value = false);
    socket.onAny((event, data) => _events.add(RealtimeEvent(event, data)));

    _socket = socket;
    socket.connect();
  }

  void _reconnectWithFreshToken() {
    final token = _ref.read(activeSessionStoreProvider)?.get()?.accessToken;
    final s = _socket;
    if (token == null || s == null) return;
    s.auth = {'token': token};
    if (!s.connected) s.connect();
  }

  /// Emits an event to the server (e.g. `call:invite`, `chat:typing`).
  void emit(String event, [dynamic data]) => _socket?.emit(event, data);

  bool get isReady => _ready;

  void disconnect() {
    _ready = false;
    _connected.value = false;
    _socket?.dispose();
    _socket = null;
  }
}

/// An untyped server event: its name and raw payload.
class RealtimeEvent {
  const RealtimeEvent(this.event, this.data);
  final String event;
  final dynamic data;
}

final realtimeServiceProvider = Provider<RealtimeService>((ref) {
  final rt = RealtimeService(ref);
  ref.onDispose(rt.disconnect);
  return rt;
});

/// Connects the socket when a role signs in and drops it on sign-out. Call once
/// from the root widget's build (idempotent via [ref.listen]).
void wireRealtimeLifecycle(WidgetRef ref) {
  final rt = ref.read(realtimeServiceProvider);
  ref.listen<AppRole?>(
    authControllerProvider.select((s) => s.role),
    (prev, role) {
      if (role == null) {
        rt.disconnect();
      } else if (role != prev) {
        rt.connect();
      }
    },
  );
}
