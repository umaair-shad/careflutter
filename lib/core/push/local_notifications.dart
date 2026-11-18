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
const kCallChannelId = 'caresaath-calls';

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
        ongoing: true,
        autoCancel: false,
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
  } catch (_) {}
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
