// Chat domain models, ported from the P4 contracts (`docs/p4-contracts.md` §2).
//
// Chat is booking-scoped: one thread per booking between the customer and the
// assigned caregiver, grouped per counterpart person across all shared bookings.

/// Message kind. `messageTypeForMime` on the server maps `image/*`→IMAGE,
/// `audio/*`→VOICE, everything else (PDF, video)→FILE; plain text is TEXT.
enum MessageType {
  text,
  image,
  file,
  voice,
  call;

  static MessageType fromWire(String? s) => switch (s) {
        'IMAGE' => MessageType.image,
        'FILE' => MessageType.file,
        'VOICE' => MessageType.voice,
        // Virtual item synthesized from a CallLog row (not a ChatMessage).
        'CALL' => MessageType.call,
        _ => MessageType.text,
      };

  bool get isMedia => this == MessageType.image || this == MessageType.file || this == MessageType.voice;
}

DateTime? _dt(dynamic v) => v == null ? null : DateTime.tryParse(v as String);

/// A single emoji reaction on a message. Unique per (message, user, emoji).
class MessageReaction {
  const MessageReaction({
    required this.id,
    required this.userId,
    required this.emoji,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String emoji;
  final DateTime? createdAt;

  factory MessageReaction.fromJson(Map<String, dynamic> j) => MessageReaction(
        id: j['id'] as String? ?? '',
        userId: j['userId'] as String? ?? '',
        emoji: j['emoji'] as String? ?? '',
        createdAt: _dt(j['createdAt']),
      );
}

/// The lightweight preview of a replied-to message carried on [ChatMessage].
class ReplyPreview {
  const ReplyPreview({
    required this.id,
    required this.senderId,
    required this.type,
    this.body,
    this.deletedAt,
  });

  final String id;
  final String senderId;
  final MessageType type;
  final String? body;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  factory ReplyPreview.fromJson(Map<String, dynamic> j) => ReplyPreview(
        id: j['id'] as String? ?? '',
        senderId: j['senderId'] as String? ?? '',
        type: MessageType.fromWire(j['type'] as String?),
        body: j['body'] as String?,
        deletedAt: _dt(j['deletedAt']),
      );
}

/// A chat message (the `present()` shape in the contract). A deleted message is
/// a tombstone: `deletedAt` set with `body`/`url`/`mimeType`/`sizeBytes` null.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.bookingId,
    required this.senderId,
    required this.type,
    required this.createdAt,
    this.body,
    this.mimeType,
    this.sizeBytes,
    this.replyToId,
    this.editedAt,
    this.deletedAt,
    this.readAt,
    this.url,
    this.reactions = const [],
    this.replyTo,
    this.callId,
    this.callStatus,
    this.durationSec,
  });

  final String id;
  final String bookingId;
  final String senderId;
  final MessageType type;
  final String? body;
  final String? mimeType;
  final int? sizeBytes;
  final String? replyToId;
  final DateTime? editedAt;
  final DateTime? deletedAt;
  final DateTime? readAt;
  final DateTime? createdAt;
  final String? url;
  final List<MessageReaction> reactions;
  final ReplyPreview? replyTo;

  /// CALL-only: id of the CallLog row and its terminal status / duration.
  final String? callId;
  final String? callStatus;
  final int? durationSec;

  bool get isDeleted => deletedAt != null;
  bool get isRead => readAt != null;
  bool get isCall => type == MessageType.call;

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'] as String? ?? '',
        bookingId: j['bookingId'] as String? ?? '',
        senderId: j['senderId'] as String? ?? '',
        type: MessageType.fromWire(j['type'] as String?),
        body: j['body'] as String?,
        mimeType: j['mimeType'] as String?,
        sizeBytes: (j['sizeBytes'] as num?)?.toInt(),
        replyToId: j['replyToId'] as String?,
        editedAt: _dt(j['editedAt']),
        deletedAt: _dt(j['deletedAt']),
        readAt: _dt(j['readAt']),
        createdAt: _dt(j['createdAt']),
        url: j['url'] as String?,
        reactions: ((j['reactions'] as List?) ?? const [])
            .map((e) => MessageReaction.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        replyTo: j['replyTo'] == null
            ? null
            : ReplyPreview.fromJson(j['replyTo'] as Map<String, dynamic>),
        callId: j['callId'] as String?,
        callStatus: j['callStatus'] as String?,
        durationSec: (j['durationSec'] as num?)?.toInt(),
      );
}

/// A conversation grouped per counterpart person across every shared booking.
/// New messages go to [activeBookingId]; a null id means the relationship is
/// read-only (all bookings ended).
class Conversation {
  const Conversation({
    required this.counterpartUserId,
    required this.counterpartName,
    this.counterpartPhotoUrl,
    required this.caregiverId,
    required this.bookingIds,
    required this.unreadCount,
    this.activeBookingId,
    this.lastMessage,
    this.lastActivityAt,
  });

  final String counterpartUserId;
  final String counterpartName;

  /// Real portrait URL from the backend conversation summary, when uploaded.
  final String? counterpartPhotoUrl;
  final String caregiverId;
  final List<String> bookingIds;
  final String? activeBookingId;
  final ChatMessage? lastMessage;
  final int unreadCount;
  final DateTime? lastActivityAt;

  bool get isReadOnly => activeBookingId == null;

  Conversation withPhoto(String? url) => Conversation(
        counterpartUserId: counterpartUserId,
        counterpartName: counterpartName,
        counterpartPhotoUrl: url?.trim().isEmpty ?? true ? null : url,
        caregiverId: caregiverId,
        bookingIds: bookingIds,
        unreadCount: unreadCount,
        activeBookingId: activeBookingId,
        lastMessage: lastMessage,
        lastActivityAt: lastActivityAt,
      );

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        counterpartUserId: j['counterpartUserId'] as String? ?? '',
        counterpartName: j['counterpartName'] as String? ?? '',
        counterpartPhotoUrl: j['counterpartPhotoUrl'] as String?,
        caregiverId: j['caregiverId'] as String? ?? '',
        bookingIds: ((j['bookingIds'] as List?) ?? const [])
            .map((e) => e as String)
            .toList(growable: false),
        activeBookingId: j['activeBookingId'] as String?,
        lastMessage: j['lastMessage'] == null
            ? null
            : ChatMessage.fromJson(j['lastMessage'] as Map<String, dynamic>),
        unreadCount: (j['unreadCount'] as num?)?.toInt() ?? 0,
        lastActivityAt: _dt(j['lastActivityAt']),
      );
}
