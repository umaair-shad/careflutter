import 'package:flutter/material.dart';

import '../../../core/theme/care_colors.dart';
import '../domain/chat_models.dart';

/// Bubbles never cross this share of the screen width.
const double kBubbleMaxWidthFactor = 0.78;

/// Fixed media thumbnail box (WhatsApp-style): every image in the thread gets
/// the same footprint regardless of source resolution, so a 12 MP photo can't
/// blow up into a full-screen bubble. Tapping opens the full-screen viewer.
const double kChatMediaThumbWidth = 220;
const double kChatMediaThumbHeight = 165;

/// Every tappable control in the thread clears the 44pt / 48dp floor.
const double kMediaControl = 44;

/// Best-effort MIME inference from a filename extension.
String guessMime(String filename) {
  final dot = filename.lastIndexOf('.');
  final ext = dot == -1 ? '' : filename.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'pdf' => 'application/pdf',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    'webm' => 'video/webm',
    'm4a' => 'audio/mp4',
    'mp3' => 'audio/mpeg',
    'aac' => 'audio/aac',
    'wav' => 'audio/wav',
    'ogg' || 'oga' || 'opus' => 'audio/ogg',
    _ => 'application/octet-stream',
  };
}

/// The server maps `video/*` onto [MessageType.file], so a video bubble is a
/// FILE message whose mime type says otherwise.
bool isVideoMessage(ChatMessage m) =>
    m.type == MessageType.file &&
    !m.isDeleted &&
    (m.mimeType ?? '').startsWith('video/');

/// `m:ss` (or `h:mm:ss` past an hour) for voice notes and video positions.
String formatDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// The shared bubble shape: teal + white for mine, surface + hairline for
/// theirs, with the corner nearest the sender squared off.
BoxDecoration chatBubbleDecoration(CareColors c, {required bool isMine}) =>
    BoxDecoration(
      color: isMine ? c.brand(700) : c.surface,
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(14),
        topRight: const Radius.circular(14),
        bottomLeft: Radius.circular(isMine ? 14 : 4),
        bottomRight: Radius.circular(isMine ? 4 : 14),
      ),
      border: isMine ? null : Border.all(color: c.border),
    );
