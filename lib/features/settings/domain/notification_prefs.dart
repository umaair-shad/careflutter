// Notification delivery preferences — the shape returned by the role-shared
// `GET /notifications/preferences` and `PATCH /notifications/preferences`
// endpoints (see backend `notifications.module.ts`). The API models a simple
// per-channel opt-in/opt-out: each channel defaults to enabled when the caller
// has no saved preference for it.

/// A single notification transport. Mirrors the backend `NotificationChannel`
/// enum (`PUSH` / `SMS` / `WHATSAPP` / `EMAIL`).
enum NotificationChannelPref {
  push('PUSH'),
  email('EMAIL'),
  sms('SMS'),
  whatsapp('WHATSAPP');

  const NotificationChannelPref(this.wire);

  /// Backend wire value (SCREAMING_SNAKE), as the API sends/expects it.
  final String wire;

  /// Parses a wire value; null for a channel this app does not model (so a new
  /// server-side channel degrades gracefully rather than crashing the screen).
  static NotificationChannelPref? fromWire(String? wire) {
    for (final v in values) {
      if (v.wire == wire) return v;
    }
    return null;
  }
}

/// One channel's opt-in state.
class NotificationPref {
  const NotificationPref({required this.channel, required this.enabled});

  final NotificationChannelPref channel;
  final bool enabled;

  /// Parses a single `{ channel, enabled }` row; null when the channel is
  /// unknown to this build.
  static NotificationPref? tryFromJson(Map<String, dynamic> json) {
    final channel = NotificationChannelPref.fromWire(json['channel'] as String?);
    if (channel == null) return null;
    return NotificationPref(
      channel: channel,
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  /// Parses the endpoint's array response, dropping any unmodelled channels.
  static List<NotificationPref> parseList(List<dynamic> data) => data
      .whereType<Map<String, dynamic>>()
      .map(tryFromJson)
      .whereType<NotificationPref>()
      .toList(growable: false);

  Map<String, dynamic> toJson() => {'channel': channel.wire, 'enabled': enabled};

  NotificationPref copyWith({bool? enabled}) =>
      NotificationPref(channel: channel, enabled: enabled ?? this.enabled);
}

/// The two role-shared endpoints, implemented identically by both role APIs
/// (`CustomerApi` / `CaregiverApi`) so the shared settings screen can call
/// whichever belongs to the active role.
abstract interface class NotificationPrefsApi {
  /// GET /notifications/preferences
  Future<List<NotificationPref>> getNotificationPreferences();

  /// PATCH /notifications/preferences — opts [channel] in/out; returns the full
  /// updated list.
  Future<List<NotificationPref>> updateNotificationPreferences({
    required NotificationChannelPref channel,
    required bool enabled,
  });
}
