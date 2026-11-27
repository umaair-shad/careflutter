import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../../features/calling/call_controller.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import '../../features/customer/data/customer_providers.dart';
import '../firebase/firebase_init.dart';
import '../realtime/realtime_invalidation.dart';
import '../realtime/realtime_service.dart';
import 'local_notifications.dart';
import 'push_service.dart';

final pushServiceProvider = Provider<PushService>((ref) => PushService());

/// Where a call push received while the app was closed is kept until the socket
/// is back and can answer it with `call:sync`.
const _pendingCallKey = 'call.pendingIncoming';

/// A call push is short-lived (the backend sends it with the ring-window TTL),
/// so stale entries must never resurrect an old overlay.
const _pendingCallTtl = Duration(seconds: 60);

/// [wirePushLifecycle] is called from the root widget's build. Stream listeners
/// must be attached once only, otherwise rebuilds duplicate call-sync handling.
bool _pushLifecycleWired = false;
bool _callReplayListenerWired = false;

/// Safety net: a call push that never turns into a real call (stale Redis entry,
/// caller hung up before sync) must not leave the phone ringing forever.
Timer? _ringGuard;

Future<void> _startRingWithGuard(WidgetRef ref) async {
  await startCallRingtone();
  _ringGuard?.cancel();
  _ringGuard = Timer(const Duration(seconds: 25), () {
    final phase = ref.read(callControllerProvider).phase;
    if (phase != CallPhase.incoming && phase != CallPhase.outgoing) {
      unawaited(stopCallRingtone());
    }
  });
}

/// Handles messages delivered while the app is in the background/terminated.
/// Notification-type messages are shown by the OS tray automatically; this is
/// the entry point for data-only messages. Must be a top-level function.
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  debugPrint('[push] bg message: ${message.messageId}');
  // A background isolate has its own bindings and Firebase app instance.
  WidgetsFlutterBinding.ensureInitialized();
  await initFirebase();
  await initLocalNotifications();
  // A push already in flight when the user signed out must not resurrect a
  // ringing notification on a logged-out phone.
  final signedInRole =
      (await SharedPreferences.getInstance()).getString('caresaath.app.role');
  if (signedInRole == null) {
    debugPrint('[push] ignored call push: no signed-in role');
    return;
  }
  // If the app was killed, the only thing that can clear our ringing
  // notification is the server's missed/ended/rejected push.
  final endedCallId = _callEndId(message.data);
  if (endedCallId != null) {
    await cancelIncomingCallNotification(endedCallId);
    // No activity channel in a killed-app isolate; harmless no-op there, but
    // it stops the native MediaPlayer when the app is merely backgrounded.
    await stopCallRingtone();
    return;
  }
  final call = _callPush(message.data);
  if (call == null) return;
  await _savePendingCall(call);
  // Show a full-screen ringing notification from the background isolate so the
  // call UI opens and the tone plays even though Dart UI is not running yet.
  final callId = call['callId']?.toString();
  if (callId != null) {
    await showIncomingCallNotification(
      callId: callId,
      visitId: call['visitId']?.toString(),
      // Call pushes are data-only on Android, so the name is no longer in the
      // FCM notification block (and never arrives as "Name is calling you").
      callerName: call['callerName']?.toString(),
    );
  }
}

/// Binds FCM to the auth lifecycle. Permission is requested only by
/// `wirePostLoginPermissions` in `core/permissions/post_login_permissions.dart`;
/// this listener never shows an OS dialog. On an explicit login the post-login
/// hook registers the device; on a restored session we register only if the
/// user already granted notifications. Sign-out always removes the token.
/// Also refreshes the unread badge/notification lists on a foreground push and
/// hands incoming-call pushes to the global call controller.
/// Call once from the root widget's build (idempotent via [ref.listen]).
void wirePushLifecycle(WidgetRef ref) {
  if (_pushLifecycleWired) return;
  _pushLifecycleWired = true;
  final push = ref.read(pushServiceProvider);

  // FCM can rotate a device token at any time; re-register so pushes keep
  // reaching this phone. Skip cleanly if Firebase was not initialized (e.g.
  // unsigned CI builds without Firebase secrets).
  if (Firebase.apps.isNotEmpty) {
    FirebaseMessaging.instance.onRegistered.listen((token) async {
      final role = ref.read(authControllerProvider).role;
      if (role == null) return;
      final dio = role == AppRole.caregiver
          ? ref.read(caregiverDioProvider)
          : ref.read(customerDioProvider);
      await push.register(role.name, dio);
    });

    // Foreground pushes → show a tray notification AND refresh cached lists.
    // (FCM only displays the tray itself while the app is backgrounded/killed.)
    FirebaseMessaging.onMessage.listen((message) async {
      await showForegroundPush(message);
      // A push means something changed on the server (booking, chat, payment,
      // notification) — refresh every cached list, not just one unread badge.
      ref.read(dataRefreshProvider).all();
      final endedCallId = _callEndId(message.data);
      if (endedCallId != null) {
        await stopCallRingtone();
        await cancelIncomingCallNotification(endedCallId);
        return;
      }
      await _onCallPush(ref, message.data);
    });

    // Tapping the "Incoming call" notification (cold start or background) should
    // restore the ring UI via the gateway, which still holds the pending call.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _onCallPush(ref, message.data);
    });
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null) _onCallPush(ref, message.data);
    }).catchError((Object e) {
      debugPrint('[push] initial message error: $e');
    });
  }

  // A locally posted full-screen call notification is not an FCM message, so a
  // cold-start tap only reaches us through its payload. Restore the ring UI.
  // Initialise first: the local-notification plugin is what records both the
  // tap callback and the full-screen-intent launch payload. Reading the tap at
  // build time (before init) silently lost the call screen on cold start.
  unawaited(initLocalNotifications().then((_) async {
    // The native receiver may have launched us directly from the FCM broadcast
    // before the background isolate saved its pending-call flag.
    final extras = await consumeIncomingCallExtras();
    final extraCallId = extras?['callId'];
    final extraVisitId = extras?['visitId'];
    if (extraCallId != null && extraCallId.isNotEmpty) {
      await _savePendingCall({
        'callId': extraCallId,
        'visitId':
            ((extraVisitId?.isNotEmpty) ?? false) ? extraVisitId : null,
        'expiresAt':
            DateTime.now().add(_pendingCallTtl).millisecondsSinceEpoch,
      });
      // Start the loop immediately: the notification's sound is one-shot, and
      // waiting for the socket/sync would leave a silent gap on cold start.
      unawaited(_startRingWithGuard(ref));
      ref.read(callControllerProvider.notifier).requestCallSync();
    }
    final tapped = consumeLocalNotificationTap();
    if (tapped == null) return;
    try {
      final decoded = jsonDecode(tapped);
      if (decoded is Map<String, dynamic>) await _onCallPush(ref, decoded);
    } on FormatException {
      // Not a call payload — nothing to restore.
    }
  }));

  // A call push that arrived while the app was closed is replayed as soon as
  // the authenticated socket is ready — NOT at build time, when there is no
  // session/socket yet and an early replay would consume the only trigger.
  _wireCallReplayOnConnect(ref);
  _replayPendingCall(ref);
  // Nothing from a previous session may sit in the tray while signed out.
  if (ref.read(authControllerProvider).role == null) {
    unawaited(cancelAllLocalNotifications());
  }

  // Single source of truth for the phone-style ring: start it while a call is
  // ringing (live socket or replayed push), stop it and drop the heads-up when
  // the call is answered/rejected/ended.
  ref.listen<CallPhase>(
    callControllerProvider.select((s) => s.phase),
    (prev, phase) async {
      final wasRinging =
          prev == CallPhase.incoming || prev == CallPhase.outgoing;
      final ringing =
          phase == CallPhase.incoming || phase == CallPhase.outgoing;
      if (ringing && !wasRinging) {
        // Incoming calls play the phone ringtone; outgoing calls play a soft
        // telephone ringback ("tuuu... tuuu...") instead of the caller's own ringtone.
        if (phase == CallPhase.incoming) {
          await startCallRingtone();
        } else {
          await startCallRingback();
        }
        final callId = ref.read(callControllerProvider).callId;
        if (callId != null) await cancelIncomingCallNotification(callId);
      } else if (!ringing && wasRinging) {
        // Capture the id BEFORE awaiting: teardown keeps it now, but an early
        // end reason must never leave the heads-up notification stuck.
        final callId = ref.read(callControllerProvider).callId;
        _ringGuard?.cancel();
        _ringGuard = null;
        await stopCallRingtone();
        if (callId != null) await cancelIncomingCallNotification(callId);
      }
    },
  );

  // A hot restart (or a restored overlay) can attach this listener after the
  // call is already ringing, so the transition above never fires. Ensure the
  // ring is running for the phase we actually see now.
  final initialPhase = ref.read(callControllerProvider).phase;
  if (initialPhase == CallPhase.incoming || initialPhase == CallPhase.outgoing) {
    unawaited(() async {
      if (initialPhase == CallPhase.incoming) {
        await startCallRingtone();
      } else {
        await startCallRingback();
      }
      final callId = ref.read(callControllerProvider).callId;
      if (callId != null) await cancelIncomingCallNotification(callId);
    }());
  }

  ref.listen<AppRole?>(
    authControllerProvider.select((s) => s.role),
    (prev, role) async {
      if (role == prev) return;
      if (role == null) {
        // Sign-out already removed the backend token. Also drop anything left
        // on this device: a ringing overlay, its notification, and the replay
        // flag that would otherwise re-open the call after the next login.
        _ringGuard?.cancel();
        _ringGuard = null;
        await stopCallRingtone();
        await cancelAllLocalNotifications();
        await _clearPendingCall();
        return;
      }
      // No prompt here. A fresh login is registered by the post-login hook;
      // a restored session is registered only with an existing grant.
      if (!await push.hasPermission()) return;
      final dio = role == AppRole.caregiver
          ? ref.read(caregiverDioProvider)
          : ref.read(customerDioProvider);
      await push.register(role.name, dio);
    },
  );
}

/// Native FCM carries `{ notificationId, event, payload: '<json string>' }`;
/// web push carries `{ call: true, callId, visitId, tag }` inside the same
/// payload. Accept either shape, but only for a real `call.incoming` push.
Map<String, dynamic>? _callPush(Map<String, dynamic> data) {
  final event = data['event']?.toString();
  Map<String, dynamic>? payload;
  final raw = data['payload'] ?? data['call'];
  if (raw is String) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) payload = Map<String, dynamic>.from(decoded);
    } on FormatException {
      return null;
    }
  } else if (raw is Map) {
    payload = Map<String, dynamic>.from(raw);
  }

  final flagged = payload?['call'] == true ||
      payload?['call'] == 'true' ||
      data['call'] == true ||
      data['call'] == 'true';
  if (event != 'call.incoming' && !flagged) return null;

  final callId = (payload?['callId'] ?? data['callId'] ?? data['notificationId'])
      ?.toString();
  if (callId == null || callId.isEmpty) return null;

  return {
    'callId': callId,
    'visitId': payload?['visitId']?.toString(),
    'callerName': payload?['callerName']?.toString(),
    'expiresAt':
        DateTime.now().add(_pendingCallTtl).millisecondsSinceEpoch,
  };
}

/// The server also pushes call.missed / call.ended / call.rejected with the
/// same `{ notificationId, event, payload }` envelope. When the app was killed,
/// these are the only signal that can clear our ringing notification.
String? _callEndId(Map<String, dynamic> data) {
  final event = data['event']?.toString();
  if (event != 'call.missed' && event != 'call.ended' && event != 'call.rejected') {
    return null;
  }
  final raw = data['payload'] ?? data['call'];
  Map<String, dynamic>? payload;
  if (raw is String) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) payload = Map<String, dynamic>.from(decoded);
    } on FormatException {
      // fall through to the flat data keys
    }
  } else if (raw is Map) {
    payload = Map<String, dynamic>.from(raw);
  }
  return (payload?['callId'] ?? data['callId'] ?? data['notificationId'])
      ?.toString();
}

Future<void> _savePendingCall(Map<String, dynamic> call) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingCallKey, jsonEncode(call));
  } catch (e) {
    debugPrint('[push] could not remember call push: $e');
  }
}

Future<void> _onCallPush(WidgetRef ref, Map<String, dynamic> data) async {
  final call = _callPush(data);
  if (call == null) return;
  await _savePendingCall(call);
  // Do NOT cancel the ringing notification here. Its sound is the only ring
  // until the live overlay starts the native loop; cancelling first caused a
  // silent gap on notification tap. The phase listener cancels it exactly when
  // the native ringtone takes over.
  // Start the loop right here too — on a notification tap the main isolate is
  // alive, so this covers the gap before the socket answers call:sync.
  unawaited(_startRingWithGuard(ref));
  // The socket may not be up yet; the controller repeats this on every connect.
  ref.read(callControllerProvider.notifier).requestCallSync();
}

/// The gateway only replays a pending invite when a client asks for it. Keep
/// asking on every successful (re)connect until the call is shown or expires.
void _wireCallReplayOnConnect(WidgetRef ref) {
  if (_callReplayListenerWired) return;
  _callReplayListenerWired = true;
  final rt = ref.read(realtimeServiceProvider);
  rt.connected.addListener(() {
    if (rt.connected.value) _replayPendingCall(ref);
  });
}

Future<void> _clearPendingCall() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingCallKey);
  } catch (e) {
    debugPrint('[push] could not clear call push: $e');
  }
}

Future<void> _replayPendingCall(WidgetRef ref) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingCallKey);
    if (raw == null) return;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      await _clearPendingCall();
      return;
    }
    final expiresAt = decoded['expiresAt'] as num?;
    if (expiresAt == null ||
        DateTime.fromMillisecondsSinceEpoch(expiresAt.toInt())
            .isBefore(DateTime.now())) {
      await _clearPendingCall();
      return;
    }
    // Already ringing/connected from a live `call:incoming` event: the saved
    // flag has done its job and must not replay a stale invite later.
    final callId = decoded['callId']?.toString();
    if (callId != null && ref.read(callControllerProvider).callId == callId) {
      await _clearPendingCall();
      return;
    }
    // No socket yet: the listener above retries when `ready` arrives.
    if (ref.read(realtimeServiceProvider).connected.value) {
      ref.read(callControllerProvider.notifier).requestCallSync();
    }
  } catch (e) {
    debugPrint('[push] could not replay call push: $e');
  }
}
