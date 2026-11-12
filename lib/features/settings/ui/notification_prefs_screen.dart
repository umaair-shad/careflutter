import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/session/session_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/domain/app_role.dart';
import '../../auth/state/auth_controller.dart';
import '../../caregiver/data/caregiver_api.dart';
import '../../customer/data/customer_api.dart';
import '../domain/notification_prefs.dart';

/// The role-shared notification-preferences client. Both role clients expose
/// the identical `/notifications/preferences` methods, so we pick whichever
/// belongs to the signed-in [role]. Takes plain values so it works with either
/// a [Ref] (provider) or a [WidgetRef] (widget).
NotificationPrefsApi _prefsApiFor(AppRole? role, Dio dio) =>
    role == AppRole.caregiver ? CaregiverApi(dio) : CustomerApi(dio);

/// GET /notifications/preferences for the active role, newest server state.
final notificationPrefsProvider =
    FutureProvider.autoDispose<List<NotificationPref>>((ref) async {
  final role = ref.watch(authControllerProvider.select((s) => s.role));
  final dio = ref.watch(activeDioProvider);
  return _prefsApiFor(role, dio).getNotificationPreferences();
});

/// Fixed display order for the channel rows (push first, chat transports last).
const _channelOrder = [
  NotificationChannelPref.push,
  NotificationChannelPref.email,
  NotificationChannelPref.sms,
  NotificationChannelPref.whatsapp,
];

/// Per-channel toggles for how CareSaath reaches the signed-in user. Used by
/// both roles (route `/settings/notifications`): the active-role Dio decides
/// whose preferences are read and written. Each switch saves on change.
class NotificationPrefsScreen extends ConsumerWidget {
  const NotificationPrefsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(notificationPrefsProvider);

    return AppScreen(
      title: t('p4Prefs.title'),
      showBack: true,
      child: async.when(
        loading: () => const _PrefsLoading(),
        error: (e, _) => Padding(
          padding: const EdgeInsets.only(top: Space.xxxl),
          child: ErrorView(
            error: e,
            onRetry: () => ref.invalidate(notificationPrefsProvider),
          ),
        ),
        data: (prefs) {
          if (prefs.isEmpty) {
            return Padding(
              padding: const EdgeInsets.only(top: Space.xxxl),
              child: EmptyView(
                icon: LucideIcons.bellOff,
                title: t('p4Prefs.empty.title'),
                text: t('p4Prefs.empty.text'),
              ),
            );
          }
          return _PrefsForm(initial: prefs);
        },
      ),
    );
  }
}

/// Stateful body: holds optimistic switch values + per-channel saving flags so
/// a toggle feels instant while the PATCH is in flight.
class _PrefsForm extends ConsumerStatefulWidget {
  const _PrefsForm({required this.initial});
  final List<NotificationPref> initial;

  @override
  ConsumerState<_PrefsForm> createState() => _PrefsFormState();
}

class _PrefsFormState extends ConsumerState<_PrefsForm> {
  late final Map<NotificationChannelPref, bool> _values = {
    for (final p in widget.initial) p.channel: p.enabled,
  };
  final _saving = <NotificationChannelPref>{};

  List<NotificationChannelPref> get _channels {
    final present = _values.keys.toList()
      ..sort((a, b) => _channelOrder.indexOf(a).compareTo(
            _channelOrder.indexOf(b),
          ));
    return present;
  }

  Future<void> _toggle(NotificationChannelPref channel, bool value) async {
    final previous = _values[channel] ?? true;
    setState(() {
      _values[channel] = value;
      _saving.add(channel);
    });
    final t = ref.read(translateProvider);
    final api = _prefsApiFor(
      ref.read(authControllerProvider.select((s) => s.role)),
      ref.read(activeDioProvider),
    );
    try {
      final updated = await api.updateNotificationPreferences(
        channel: channel,
        enabled: value,
      );
      if (!mounted) return;
      setState(() {
        for (final p in updated) {
          _values[p.channel] = p.enabled;
        }
      });
      AppToast.show(context, t('p4Prefs.saved'));
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _values[channel] = previous); // revert
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving.remove(channel));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final channels = _channels;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Entrance(child: _IntroCard(t: t)),
        const SizedBox(height: Space.xl),
        AppText(t('p4Prefs.channelsHeading'),
            variant: TypeVariant.small,
            weight: AppFontWeight.bold,
            color: context.care.textMuted),
        const SizedBox(height: Space.sm),
        for (var i = 0; i < channels.length; i++) ...[
          Entrance(
            delay: Duration(milliseconds: 60 + i * 55),
            child: _ChannelTile(
              t: t,
              channel: channels[i],
              value: _values[channels[i]] ?? true,
              saving: _saving.contains(channels[i]),
              onChanged: (v) => _toggle(channels[i], v),
            ),
          ),
          if (i < channels.length - 1) const SizedBox(height: Space.md),
        ],
        const SizedBox(height: Space.xl),
        Entrance(
          delay: const Duration(milliseconds: 220),
          child: _SafetyNote(t: t),
        ),
      ],
    );
  }
}

/// A hero card framing what this screen controls.
class _IntroCard extends StatelessWidget {
  const _IntroCard({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [c.brand(700), c.brand(500)],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: const Icon(LucideIcons.bellRing,
                size: 22, color: Colors.white),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4Prefs.intro.title'),
                    variant: TypeVariant.lead,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white),
                const SizedBox(height: 2),
                AppText(t('p4Prefs.intro.text'),
                    variant: TypeVariant.small,
                    color: Colors.white.withValues(alpha: 0.9),
                    maxLines: 3),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon + title + sub-text + switch for a single delivery channel.
class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.t,
    required this.channel,
    required this.value,
    required this.saving,
    required this.onChanged,
  });

  final Translate t;
  final NotificationChannelPref channel;
  final bool value;
  final bool saving;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final meta = _meta(context, channel);
    return PremiumCard(
      padding: const EdgeInsets.symmetric(
          horizontal: Space.lg, vertical: Space.md),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: meta.tint.withValues(alpha: c.isDark ? 0.24 : 0.12),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(meta.icon, size: 20, color: meta.tint),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4Prefs.channel.${meta.key}.title'),
                    weight: AppFontWeight.bold, maxLines: 1),
                const SizedBox(height: 1),
                AppText(t('p4Prefs.channel.${meta.key}.desc'),
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    maxLines: 2),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          SizedBox(
            width: 28,
            height: 28,
            child: saving
                ? Padding(
                    padding: const EdgeInsets.all(6),
                    child: CircularProgressIndicator(
                        strokeWidth: 2.2, color: c.brand(600)),
                  )
                : const SizedBox.shrink(),
          ),
          Switch(
            value: value,
            onChanged: saving ? null : onChanged,
            activeThumbColor: c.brand(600),
          ),
        ],
      ),
    );
  }
}

/// A reassurance that safety-critical alerts bypass these preferences.
class _SafetyNote extends StatelessWidget {
  const _SafetyNote({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.dangerSoft,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.shieldAlert, size: 20, color: c.danger),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4Prefs.safetyNote.title'),
                    weight: AppFontWeight.bold,
                    variant: TypeVariant.small,
                    color: c.danger),
                const SizedBox(height: 2),
                AppText(t('p4Prefs.safetyNote.text'),
                    variant: TypeVariant.caption, color: c.textMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon, tint and i18n key for a channel.
({IconData icon, Color tint, String key}) _meta(
    BuildContext ctx, NotificationChannelPref channel) {
  final c = ctx.care;
  switch (channel) {
    case NotificationChannelPref.push:
      return (icon: LucideIcons.smartphone, tint: c.brand(600), key: 'push');
    case NotificationChannelPref.email:
      return (icon: LucideIcons.mail, tint: c.feedback('info600'), key: 'email');
    case NotificationChannelPref.sms:
      return (
        icon: LucideIcons.messageSquare,
        tint: c.feedback('success600'),
        key: 'sms'
      );
    case NotificationChannelPref.whatsapp:
      return (
        icon: LucideIcons.messageCircle,
        tint: c.feedback('success600'),
        key: 'whatsapp'
      );
  }
}

/// Skeleton placeholder for the loading state.
class _PrefsLoading extends StatelessWidget {
  const _PrefsLoading();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Skeleton(height: 92, radius: 20),
        const SizedBox(height: Space.xl),
        for (var i = 0; i < 4; i++) ...[
          const Skeleton(height: 70, radius: 20),
          if (i < 3) const SizedBox(height: Space.md),
        ],
      ],
    );
  }
}
