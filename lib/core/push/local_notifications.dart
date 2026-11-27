import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Channel ids must match the backend `NativePushService` constants. The
/// Android channels themselves are created natively in MainActivity.kt (so a
/// push arriving before the first Flutter frame still has a channel), but
/// creating them here too is harmless and keeps iOS/Android in one place.
const kAlertChannelId = 'caresaath-default';
// Android notification channels are IMMUTABLE after their sound is set. The
// old channel kept the original short/silent tone even after the wav was
// replaced, so calls need a fresh channel id for the new 30-second ringtone.
const kCallChannelId = 'caresaath-calls-v3';

/// Native hook for a looping ringtone (MainActivity.kt). Navigation sounds and
/// other platforms simply ignore the missing method.
const _callAudioChannel = MethodChannel('com.caresaath/call_audio');

/// Starts the phone-style looping ring while a call is ringing. Idempotent
/// natively, so repeated phase changes never stack two players.
Future<void> startCallRingtone() async {
  try {
    await _callAudioChannel.invokeMethod<void>('startRingtone');
  } catch (e) {
    // A background FCM isolate has no activity engine, so this channel is not
    // registered there. The notification's ringing channel keeps sounding;
    // logging the failure makes it distinguishable from a broken ringtone.
    debugPrint('[push] startRingtone unavailable: $e');
  }
}

/// Native caller ringback tone ("tuuu... tuuu...") played only on outgoing calls.
Future<void> startCallRingback() async {
  try {
    await _callAudioChannel.invokeMethod<void>('startRingback');
  } catch (e) {
    debugPrint('[push] startRingback unavailable: $e');
  }
}

/// Android 14+ gates full-screen call intents behind a user grant. Ask for it
/// once after login so the call screen can open over the lock screen.
Future<void> ensureCallScreenPermission() async {
  try {
    await _callAudioChannel.invokeMethod<void>('ensureFullScreenIntent');
  } catch (e) {
    debugPrint('[push] ensureFullScreenIntent failed: $e');
  }
}

/// True only when the OS still requires the lock-screen call permission.
Future<bool> needsCallScreenPermission() async {
  try {
    return await _callAudioChannel.invokeMethod<bool>('needsFullScreenIntent') ??
        false;
  } catch (e) {
    debugPrint('[push] needsFullScreenIntent failed: $e');
    return false;
  }
}

/// MIUI/ColorOS/Funtouch/EMUI and friends need their auto-start and overlay
/// toggles explained even when no dedicated settings intent resolves.
Future<bool> isOemDevice() async {
  try {
    return await _callAudioChannel.invokeMethod<bool>('isOemDevice') ?? false;
  } catch (e) {
    debugPrint('[push] isOemDevice failed: $e');
    return false;
  }
}

/// Whether this phone exposes an OEM auto-start settings screen.
Future<bool> canOpenAutostartSettings() async {
  try {
    return await _callAudioChannel
            .invokeMethod<bool>('canOpenAutostartSettings') ??
        false;
  } catch (e) {
    debugPrint('[push] canOpenAutostartSettings failed: $e');
    return false;
  }
}

/// Opens the phone maker's auto-start list (or app details as a fallback).
Future<void> openAutostartSettings() async {
  try {
    await _callAudioChannel.invokeMethod<void>('openAutostartSettings');
  } catch (e) {
    debugPrint('[push] openAutostartSettings failed: $e');
  }
}

/// MIUI blocks full-screen call intents unless the app is also allowed to show
/// over the lock screen. There is no runtime dialog for it, so the setup walks
/// the user to the OEM permission editor (or the standard overlay setting).
Future<bool> needsOverlayPermission() async {
  try {
    return await _callAudioChannel.invokeMethod<bool>('needsOverlayPermission') ??
        false;
  } catch (e) {
    debugPrint('[push] needsOverlayPermission failed: $e');
    return false;
  }
}

Future<void> ensureOverlayPermission() async {
  try {
    await _callAudioChannel.invokeMethod<void>('ensureOverlayPermission');
  } catch (e) {
    debugPrint('[push] ensureOverlayPermission failed: $e');
  }
}

/// Extras written by the native FCM wake receiver when it launches the app.
/// Reading them lets Dart replay the call even if the background isolate has
/// not written its pending-call flag yet.
Future<Map<String, String>?> consumeIncomingCallExtras() async {
  try {
    return await _callAudioChannel
        .invokeMapMethod<String, String>('consumeIncomingCallExtras');
  } catch (e) {
    debugPrint('[push] consumeIncomingCallExtras failed: $e');
    return null;
  }
}

Future<void> stopCallRingtone() async {
  try {
    await _callAudioChannel.invokeMethod<void>('stopRingtone');
  } catch (e) {
    debugPrint('[push] stopRingtone unavailable: $e');
  }
}

/// Shows the heads-up/full-screen incoming-call notification. On Android the
/// full-screen intent opens the call UI automatically even when the app was
/// killed, and the ringing channel plays the tone. Safe from a background
/// isolate. The payload is parseable by `_callPush` after the user opens it.
Future<void> showIncomingCallNotification({
  required String callId,
  String? visitId,
  String? callerName,
}) async {
  await initLocalNotifications();
  // Replace an older ring for this call instead of stacking notifications.
  await _plugin.cancel(id: callId.hashCode);
  await _plugin.show(
    id: callId.hashCode,
    title: 'Incoming call',
    body: (callerName ?? '').isNotEmpty
        ? '$callerName is calling you'
        : 'CareSaath',
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        kCallChannelId,
        'Incoming calls',
        channelDescription: 'Ringing for incoming CareSaath calls',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.call,
        fullScreenIntent: true,
        // Dismissible safety net: if the end event is lost while the app is
        // killed, the user can still swipe the ring away instead of being
        // stuck with a permanent "Incoming call" notification.
        ongoing: false,
        autoCancel: true,
        sound: const RawResourceAndroidNotificationSound('ringtone'),
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        tag: callId,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        sound: 'default',
      ),
    ),
    payload: jsonEncode({
      'event': 'call.incoming',
      'callId': callId,
      'visitId': visitId,
      'call': true,
    }),
  );
}

Future<void> cancelIncomingCallNotification(String callId) async {
  try {
    await _plugin.cancel(id: callId.hashCode);
  } catch (e) {
    debugPrint('[push] cancel call notification failed: $e');
  }
}

/// On sign-out nothing from the previous user may remain in the tray —
/// including an incoming-call notification that never received its end event.
Future<void> cancelAllLocalNotifications() async {
  try {
    await initLocalNotifications();
    await _plugin.cancelAll();
  } catch (e) {
    debugPrint('[push] cancelAll failed: $e');
  }
}

final FlutterLocalNotificationsPlugin _plugin =
    FlutterLocalNotificationsPlugin();

bool _initialised = false;

/// Called from the background isolate as well as the UI isolate. Safe to call
/// repeatedly — the plugin guards its own native channel setup.
Future<void> initLocalNotifications() async {
  if (_initialised) return;
  await _plugin.initialize(
    settings: InitializationSettings(
      android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: const DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
    onDidReceiveNotificationResponse: (response) {
      _lastTap = response.payload;
    },
  );
  // A full-screen intent launches MainActivity WITHOUT calling the tap
  // callback. Read the launch payload explicitly so the incoming-call overlay
  // is restored on cold start instead of just opening the home screen.
  final launch = await _plugin.getNotificationAppLaunchDetails();
  if (launch?.didNotificationLaunchApp == true &&
      launch?.notificationResponse?.payload != null) {
    _lastTap = launch!.notificationResponse!.payload;
  }
  // Only mark ready after the plugin is actually initialised — a failed first
  // attempt must be retried instead of silently disabling all local pushes.
  _initialised = true;
}

/// Payload of the last notification the user tapped. The call push replay in
/// `push_providers.dart` reads this on resume to restore the incoming UI.
String? _lastTap;
String? consumeLocalNotificationTap() {
  final payload = _lastTap;
  _lastTap = null;
  return payload;
}

/// Shows a tray notification for a push delivered while the app is in the
/// foreground (FCM itself only shows the OS tray when the app is backgrounded).
/// A call push uses the dedicated ringing channel; everything else uses the
/// ordinary alerts channel.
Future<void> showForegroundPush(RemoteMessage message) async {
  final isCall = message.data['event'] == 'call.incoming' ||
      message.data['call'] == true ||
      message.data['call'] == 'true';
  // Foreground calls are handled by the live call overlay + native ringtone;
  // a second tray notification here would only duplicate the ring.
  if (isCall) return;
  final title = message.notification?.title ??
      (isCall ? 'Incoming call' : 'CareSaath');
  final body = message.notification?.body ?? '';
  if (title.isEmpty && body.isEmpty) return;

  await initLocalNotifications();
  final channelId = isCall ? kCallChannelId : kAlertChannelId;
  await _plugin.show(
    id: message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
    title: title,
    body: body,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        isCall ? 'Incoming calls' : 'CareSaath notifications',
        channelDescription: isCall
            ? 'Ringing for incoming CareSaath calls'
            : 'Booking, payment, safety and chat updates',
        importance: Importance.high,
        priority: Priority.high,
        tag: message.messageId,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        sound: 'default',
      ),
    ),
    payload: jsonEncode(message.data),
  );
}
