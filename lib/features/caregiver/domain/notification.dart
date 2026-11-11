import 'enums.dart';

/// A delivered notification (`AppNotification` in caregiver.ts). The app shows
/// PUSH rows only.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.channel,
    required this.event,
    required this.payload,
    required this.status,
    required this.title,
    required this.body,
    required this.sentAt,
    required this.readAt,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final NotificationChannel channel;
  final String event;
  final Map<String, dynamic> payload;
  final NotificationStatus status;

  /// Server-written English copy; shown for events the app has no wording for.
  final String? title;
  final String? body;
  final String? sentAt;

  /// Null while unread; set when marked read (POST /notifications/read).
  final String? readAt;
  final String createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as String,
        userId: j['userId'] as String,
        channel: NotificationChannel.fromWire(j['channel'] as String),
        event: j['event'] as String,
        payload: (j['payload'] as Map<String, dynamic>?) ?? const {},
        status: NotificationStatus.fromWire(j['status'] as String),
        title: j['title'] as String?,
        body: j['body'] as String?,
        sentAt: j['sentAt'] as String?,
        readAt: j['readAt'] as String?,
        createdAt: j['createdAt'] as String,
      );
}
