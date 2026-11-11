/// An in-app notification row (`AppNotification`). The app shows PUSH rows only.
/// `readAt` is null while unread.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.channel,
    required this.event,
    required this.payload,
    required this.status,
    this.title,
    this.body,
    this.sentAt,
    this.readAt,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String channel; // NotificationChannel: 'SMS' | 'WHATSAPP' | 'PUSH'
  final String event;
  final Map<String, dynamic> payload;
  final String status; // 'QUEUED' | 'SENT' | 'FAILED'
  final String? title;
  final String? body;
  final String? sentAt;
  final String? readAt;
  final String createdAt;

  bool get isRead => readAt != null;

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as String,
        userId: j['userId'] as String? ?? '',
        channel: j['channel'] as String? ?? '',
        event: j['event'] as String? ?? '',
        payload: (j['payload'] as Map?)?.cast<String, dynamic>() ?? const {},
        status: j['status'] as String? ?? '',
        title: j['title'] as String?,
        body: j['body'] as String?,
        sentAt: j['sentAt'] as String?,
        readAt: j['readAt'] as String?,
        createdAt: j['createdAt'] as String? ?? '',
      );
}
