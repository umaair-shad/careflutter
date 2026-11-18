import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Channel ids must match the backend `NativePushService` constants. The
/// Android channels themselves are created natively in MainActivity.kt (so a
/// push arriving before the first Flutter frame still has a channel), but
/// creating them here too is harmless and keeps iOS/Android in one place.
const kAlertChannelId = 'caresaath-default';
const kCallChannelId = 'caresaath-calls';

final FlutterLocalNotificationsPlugin _plugin =
    FlutterLocalNotificationsPlugin();

bool _initialised = false;

/// Called from the background isolate as well as the UI isolate. Safe to call
/// repeatedly — the plugin guards its own native channel setup.
Future<void> initLocalNotifications() async {
  if (_initialised) return;
  _initialised = true;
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
