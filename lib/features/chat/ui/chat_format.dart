import '../domain/chat_models.dart';

/// Up-to-two-letter initials from a display name.
String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  final first = parts.first.substring(0, 1);
  final last = parts.last.substring(0, 1);
  return '$first$last'.toUpperCase();
}

/// A compact relative time for list rows ("now", "5m", "3h", "2d", "Jan 4").
String relativeTime(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inSeconds < 45) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  if (d.inDays < 7) return '${d.inDays}d';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[at.month - 1]} ${at.day}';
}

/// Wall-clock HH:MM (24h) for a message bubble timestamp.
String clockTime(DateTime at) {
  final h = at.hour.toString().padLeft(2, '0');
  final m = at.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// One-line inbox preview for a conversation's last message.
String conversationPreview(ChatMessage? m) {
  if (m == null) return 'No messages yet';
  if (m.isDeleted) return 'Message deleted';
  return switch (m.type) {
    MessageType.image => '📷 Photo',
    MessageType.file => '📎 File',
    MessageType.voice => '🎤 Voice message',
    MessageType.text => (m.body == null || m.body!.trim().isEmpty)
        ? 'Message'
        : m.body!.trim(),
  };
}

/// Human-readable byte size for a file chip.
String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  const units = ['B', 'KB', 'MB', 'GB'];
  var size = bytes.toDouble();
  var u = 0;
  while (size >= 1024 && u < units.length - 1) {
    size /= 1024;
    u++;
  }
  final s = size >= 10 || u == 0 ? size.toStringAsFixed(0) : size.toStringAsFixed(1);
  return '$s ${units[u]}';
}
