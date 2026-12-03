import 'dart:io';

import 'package:flutter/material.dart';

/// Server-calibrated clock + explicit Asia/Karachi (PKT = UTC+5, no DST)
/// calendar helpers so countdowns and booking/visit windows never drift when
/// the user's device clock or OS timezone is skewed.
class ServerClock {
  ServerClock._();
  static int _offsetMs = 0;

  static void capture(String? httpDateHeader) {
    if (httpDateHeader == null || httpDateHeader.trim().isEmpty) return;
    try {
      final serverUtc = HttpDate.parse(httpDateHeader);
      final diff =
          serverUtc.millisecondsSinceEpoch - DateTime.now().toUtc().millisecondsSinceEpoch;
      _offsetMs = diff.abs() > 2000 ? diff : 0;
    } catch (_) {
      // Ignore malformed headers cleanly.
    }
  }

  static DateTime nowUtc() => DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().toUtc().millisecondsSinceEpoch + _offsetMs,
        isUtc: true,
      );

  /// Current Pakistan Standard Time represented as a UTC-backed wall-clock DateTime
  /// (`year/month/day/hour/minute` are PKT regardless of device timezone).
  static DateTime pktNow() => nowUtc().add(const Duration(hours: 5));
}

/// Converts any instant (defaults to [ServerClock.nowUtc]) into a PKT `YYYY-MM-DD`.
String pktDateKey([DateTime? instant]) {
  final pkt = (instant ?? ServerClock.nowUtc()).toUtc().add(const Duration(hours: 5));
  return '${pkt.year.toString().padLeft(4, '0')}-${pkt.month.toString().padLeft(2, '0')}-${pkt.day.toString().padLeft(2, '0')}';
}

/// Exact UTC instant for a Pakistan calendar date (`YYYY-MM-DD`) and `HH:mm`.
DateTime pktVisitStartUtc(String dateOnly, String hhmm) {
  final parts = dateOnly.substring(0, 10).split('-');
  final y = int.parse(parts[0]);
  final m = int.parse(parts[1]);
  final d = int.parse(parts[2]);
  final tp = hhmm.split(':');
  final h = int.tryParse(tp.first) ?? 0;
  final min = int.tryParse(tp.length > 1 ? tp[1] : '0') ?? 0;
  // PKT = UTC+5 -> subtract 5 hours from PKT wall time to obtain exact UTC instant.
  return DateTime.utc(y, m, d, h - 5, min);
}

/// True when `dateOnly + timeWindowEnd` in Asia/Karachi is already in the past.
bool isPktSlotInPast(String dateOnly, String timeWindowEnd, {DateTime? nowUtc}) {
  final endUtc = pktVisitStartUtc(dateOnly, timeWindowEnd);
  return !endUtc.isAfter(nowUtc ?? ServerClock.nowUtc());
}

/// True when a scheduled visit can begin travel (within 30 min of window start
/// through window end + grace), evaluated strictly in Asia/Karachi time.
({bool canStart, String? reason}) checkVisitTravelWindow({
  required String scheduledDate,
  required String timeWindowStart,
  required String timeWindowEnd,
  bool isImmediate = false,
  DateTime? nowUtc,
}) {
  if (isImmediate) return (canStart: true, reason: null);
  final now = nowUtc ?? ServerClock.nowUtc();
  final startUtc = pktVisitStartUtc(scheduledDate, timeWindowStart);
  final earliestStart = startUtc.subtract(const Duration(minutes: 30));
  if (now.isBefore(earliestStart)) {
    return (canStart: false, reason: 'tooEarly');
  }
  return (canStart: true, reason: null);
}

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
