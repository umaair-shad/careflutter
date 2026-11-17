import 'package:flutter/material.dart';

/// One shared clock-time formatter for the whole app.
///
/// Backend wire values are `HH:mm` (24-hour) and must stay that way on requests.
/// Convert only at the display edge so every screen shows the same 12-hour
/// `h:mm AM` / `h:mm PM` style.
String formatTime12(String value) {
  final s = value.trim();
  if (s.isEmpty) return '';
  // Already 12-hour (e.g. from a locale-formatted DateTime) — leave it alone.
  if (RegExp(r'\b(am|pm)\b', caseSensitive: false).hasMatch(s)) return s;
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(s);
  if (match == null) return s;
  final hour = int.tryParse(match.group(1)!) ?? 0;
  final minute = match.group(2)!;
  final suffix = hour >= 12 ? 'PM' : 'AM';
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  return '$h12:$minute $suffix';
}

/// `h:mm AM` from a `DateTime` (its local hour/minute).
String formatDateTimeTime12(DateTime at) =>
    formatTime12('${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}');

/// `h:mm AM` from a `TimeOfDay`.
String formatTimeOfDay12(TimeOfDay time) =>
    formatTime12('${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}');

/// `9:00 AM – 5:00 PM` from two backend `HH:mm` values.
String formatTimeRange12(String start, String end) =>
    '${formatTime12(start)} – ${formatTime12(end)}';
