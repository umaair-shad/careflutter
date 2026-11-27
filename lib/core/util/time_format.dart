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

/// Human-friendly ETA duration: `12 min`, `1h 25m`, or `2d 3h` instead of
/// unreadable numbers like `11430 min`.
String formatEtaDuration(int minutes) {
  if (minutes <= 0) return 'Arriving now';
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final remMin = minutes % 60;
  if (hours < 24) {
    return remMin > 0 ? '${hours}h ${remMin}m' : '${hours}h';
  }
  final days = hours ~/ 24;
  final remHours = hours % 24;
  return remHours > 0 ? '${days}d ${remHours}h' : '${days}d';
}
