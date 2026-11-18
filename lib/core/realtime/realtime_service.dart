import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../config/env.dart';
import '../network/auth_interceptor.dart';
import '../session/session_providers.dart';
import '../session/session_store.dart';

/// A single Socket.IO connection to the realtime gateway, authenticated with
/// the active role's JWT access token. One instance per signed-in session;
/// shared by chat, calling, visit ETA and every live-invalidation bridge.
///
/// The token is supplied through `setAuthFn`, so EVERY (re)connect reads the
/// freshest token instead of a snapshot taken at app start. A REST refresh or
/// an `auth.expired` event therefore repairs the socket instead of leaving the
/// app silently disconnected (which used to kill both customer live updates
/// and incoming call delivery).
class RealtimeService {
  RealtimeService(this._ref);
  final Ref _ref;

  io.Socket? _socket;
  bool _ready = false;
  SessionStore? _store;
  VoidCallback? _tokenListener;
  String? _connectedToken;
  bool _recovering = false;
  bool _reconnectScheduled = false;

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
    final store = _ref.read(activeSessionStoreProvider);
    final token = store?.get()?.accessToken;
    if (store == null || token == null) return;

    _store = store;
    _connectedToken = token;
    // AuthInterceptor rotates tokens on every REST call. Re-authenticate the
    // socket as soon as that happens; otherwise the gateway drops us when the
    // old token's expiry timer fires and live sync stops working.
    _tokenListener = () {
      final current = store.get()?.accessToken;
      if (current == null) {
        disconnect();
      } else if (current != _connectedToken) {
        _scheduleHardReconnect();
      }
    };
    store.addListener(_tokenListener!);

    final builder = io.OptionBuilder()
        .setTransports(['websocket'])
        .disableAutoConnect()
        .setAuthFn((callback) =>
            callback({'token': store.get()?.accessToken ?? token}))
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
      _recoverAuth(socket);
    });
    socket.on('auth.expired', (_) {
      // Token lapsed; refresh it and reconnect with the new handshake value.
      _connected.value = false;
      _recoverAuth(socket);
    });
    socket.onDisconnect((_) {
      _ready = false;
      _connected.value = false;
    });
    socket.onAny((event, data) => _events.add(RealtimeEvent(event, data)));

    _socket = socket;
    socket.connect();
  }

  /// Never reconnect with the same stale token: refresh first when the store
  /// has not already moved on. `setAuthFn` picks up the rotated value.
  Future<void> _recoverAuth(io.Socket source) async {
    if (!identical(source, _socket) || _recovering) return;
    _recovering = true;
    try {
      final current = _store?.get()?.accessToken;
      if (current != null && current != _connectedToken) {
        _scheduleHardReconnect();
        return;
      }
      final dio = _ref.read(activeDioProvider);
      for (final interceptor in dio.interceptors) {
        if (interceptor is AuthInterceptor) {
          if (await interceptor.refresh()) _scheduleHardReconnect();
          break;
        }
      }
    } catch (e) {
      debugPrint('[rt] auth recovery failed: $e');
    } finally {
      _recovering = false;
    }
  }

  void _scheduleHardReconnect() {
    if (_reconnectScheduled) return;
    _reconnectScheduled = true;
    // Let SessionStore finish notifying its listeners before we replace it.
    scheduleMicrotask(() {
      _reconnectScheduled = false;
      if (_ref.read(activeSessionStoreProvider) == null) return;
      disconnect();
      connect();
    });
  }

  /// Emits an event to the server (e.g. `call:invite`, `chat:typing`).
  void emit(String event, [dynamic data]) => _socket?.emit(event, data);

  bool get isReady => _ready;

  void disconnect() {
    _ready = false;
    _connected.value = false;
    if (_store != null && _tokenListener != null) {
      _store!.removeListener(_tokenListener!);
    }
    _store = null;
    _tokenListener = null;
    _connectedToken = null;
    _recovering = false;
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
  // Covers hot reload / an already-restored session: ref.listen alone only
  // fires on the NEXT role change.
  if (ref.read(authControllerProvider.select((s) => s.role)) != null) {
    rt.connect();
  }
  ref.listen<AppRole?>(
    authControllerProvider.select((s) => s.role),
    (prev, role) {
      if (role == null) {
        rt.disconnect();
      } else if (role != prev) {
        // Force a fresh handshake: the previous socket may belong to the
        // other role's session store and old token.
        rt.disconnect();
        rt.connect();
      }
    },
  );
}
