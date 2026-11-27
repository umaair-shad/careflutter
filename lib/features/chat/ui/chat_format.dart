import '../../../core/i18n/translate.dart';
import '../../../core/util/time_format.dart';
import '../domain/chat_models.dart';

const _monthKeys = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun',
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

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
String relativeTime(DateTime at, Translate t) {
  final d = DateTime.now().difference(at);
  if (d.inSeconds < 45) return t('p4Chat.time.now');
  if (d.inMinutes < 60) return t('p4Chat.time.minutes', {'n': d.inMinutes});
  if (d.inHours < 24) return t('p4Chat.time.hours', {'n': d.inHours});
  if (d.inDays < 7) return t('p4Chat.time.days', {'n': d.inDays});
  final month = t('p4Chat.time.months.${_monthKeys[at.month - 1]}');
  return t('p4Chat.time.monthDay', {'month': month, 'day': at.day});
}

/// Wall-clock `h:mm AM` for a message bubble timestamp.
String clockTime(DateTime at) => formatDateTimeTime12(at);

/// One-line inbox preview for a conversation's last message.
String conversationPreview(ChatMessage? m, Translate t) {
  if (m == null) return t('p4Chat.preview.none');
  if (m.isDeleted) return t('p4Chat.bubble.deleted');
  return switch (m.type) {
    MessageType.image => t('p4Chat.media.photo'),
    MessageType.file => t('p4Chat.media.file'),
    MessageType.voice => t('p4Chat.media.voice'),
    MessageType.call => _callPreview(m, t),
    MessageType.text => (m.body == null || m.body!.trim().isEmpty)
        ? t('p4Chat.preview.message')
        : m.body!.trim(),
  };
}

String _callPreview(ChatMessage m, Translate t) {
  final status = (m.callStatus ?? '').toUpperCase();
  final sec = m.durationSec ?? 0;
  if (status == 'MISSED' || status == 'NO_ANSWER') {
    return 'Missed voice call';
  }
  if (status == 'DECLINED' || status == 'REJECTED') {
    return 'Declined voice call';
  }
  if (sec > 0) {
    final mins = sec ~/ 60;
    final rem = sec % 60;
    final dur = mins > 0 ? '${mins}m ${rem}s' : '${rem}s';
    return 'Voice call · $dur';
  }
  return 'Voice call';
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
