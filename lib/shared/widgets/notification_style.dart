import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import 'tinted_icon.dart';

/// The single source of truth for notification icon + colour, shared by both
/// roles. Change a category here and the customer *and* caregiver lists update
/// together — no more "one screen has colourful chips, the other has grey bells".
enum NotificationCategory {
  payment,
  booking,
  visit,
  review,
  alert,
  message,
  system,
}

extension NotificationCategoryStyle on NotificationCategory {
  IconData get icon => switch (this) {
        NotificationCategory.payment => LucideIcons.wallet,
        NotificationCategory.booking => LucideIcons.clipboardList,
        NotificationCategory.visit => LucideIcons.calendarCheck,
        NotificationCategory.review => LucideIcons.star,
        NotificationCategory.alert => LucideIcons.triangleAlert,
        NotificationCategory.message => LucideIcons.messageSquare,
        NotificationCategory.system => LucideIcons.bell,
      };

  IconTone get tone => switch (this) {
        NotificationCategory.payment => IconTone.emerald,
        NotificationCategory.booking => IconTone.blue,
        NotificationCategory.visit => IconTone.violet,
        NotificationCategory.review => IconTone.amber,
        NotificationCategory.alert => IconTone.rose,
        NotificationCategory.message => IconTone.teal,
        NotificationCategory.system => IconTone.slate,
      };
}

/// Maps a real backend event string from `backend/src/notifications/events.ts`
/// (e.g. `booking.confirmed`, `payout.transferred`, `safety_incident.sos`) to
/// one stable visual category. Matching is deliberately keyword-based so new
/// backend event names inherit a sensible style without a code change.
NotificationCategory notificationCategory(String raw) {
  final e = raw.toLowerCase();
  if (e.contains('cancel') ||
      e.contains('declin') ||
      e.contains('missed') ||
      e.contains('alert') ||
      e.contains('sos') ||
      e.contains('emergency') ||
      e.contains('warning') ||
      e.contains('dispute')) {
    return NotificationCategory.alert;
  }
  if (e.contains('payout') ||
      e.contains('payment') ||
      e.contains('earning') ||
      e.contains('refund') ||
      e.contains('invoice')) {
    return NotificationCategory.payment;
  }
  if (e.contains('booking') ||
      e.contains('request') ||
      e.contains('offer') ||
      e.contains('appointment')) {
    return NotificationCategory.booking;
  }
  if (e.contains('visit') ||
      e.contains('schedule') ||
      e.contains('reminder') ||
      e.contains('checkin') ||
      e.contains('check_in')) {
    return NotificationCategory.visit;
  }
  if (e.contains('review') ||
      e.contains('rating') ||
      e.contains('feedback')) {
    return NotificationCategory.review;
  }
  if (e.contains('message') || e.contains('chat') || e.contains('call')) {
    return NotificationCategory.message;
  }
  return NotificationCategory.system;
}

/// The standard notification leading: category chip + unread dot. Both roles
/// use this widget, so spacing, tint and the dot are identical everywhere.
class NotificationCategoryIcon extends StatelessWidget {
  const NotificationCategoryIcon({
    super.key,
    required this.event,
    this.unread = false,
  });

  final String event;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final style = notificationCategory(event);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        TintedIcon(icon: style.icon, tone: style.tone),
        if (unread)
          Positioned(
            right: -1,
            top: -1,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: c.accent(500),
                shape: BoxShape.circle,
                border: Border.all(color: c.brand(50), width: 2),
              ),
            ),
          ),
      ],
    );
  }
}
