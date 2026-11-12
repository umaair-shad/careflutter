import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/notification.dart';

/// GET /notifications — the caregiver's delivered notifications, newest first.
final caregiverNotificationsProvider =
    FutureProvider.autoDispose<List<AppNotification>>((ref) async {
  final res = await ref.watch(caregiverApiProvider).notifications(limit: 50);
  return res.items;
});

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Relative-ish timestamp: "Just now", "3h ago", or a date for older items.
String _fmtWhen(Translate t, String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final local = d.toLocal();
  final diff = DateTime.now().difference(local);
  if (diff.inMinutes < 1) return t('p4CaregiverB.notifications.when.justNow');
  if (diff.inMinutes < 60) {
    return t('p4CaregiverB.notifications.when.minutesAgo',
        {'n': diff.inMinutes});
  }
  if (diff.inHours < 24) {
    return t('p4CaregiverB.notifications.when.hoursAgo', {'n': diff.inHours});
  }
  if (diff.inDays < 7) {
    return t('p4CaregiverB.notifications.when.daysAgo', {'n': diff.inDays});
  }
  return '${local.day} ${_months[local.month - 1]} ${local.year}';
}

/// Falls back to a readable label when the server sends no copy for an event.
String _titleFor(Translate t, AppNotification n) {
  final title = n.title;
  if (title != null && title.trim().isNotEmpty) return title;
  final words = n.event
      .toLowerCase()
      .split(RegExp(r'[._]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return t('p4CaregiverB.notifications.fallbackTitle');
  return words.first[0].toUpperCase() + words.first.substring(1) +
      (words.length > 1 ? ' ${words.sublist(1).join(' ')}' : '');
}

/// The caregiver's notifications with a "Mark all read" action and
/// pull-to-refresh. Unread rows carry a brand dot.
class CgNotificationsScreen extends ConsumerStatefulWidget {
  const CgNotificationsScreen({super.key});

  @override
  ConsumerState<CgNotificationsScreen> createState() =>
      _CgNotificationsScreenState();
}

class _CgNotificationsScreenState extends ConsumerState<CgNotificationsScreen> {
  bool _marking = false;

  Future<void> _markAllRead() async {
    setState(() => _marking = true);
    try {
      await ref.read(caregiverApiProvider).markNotificationsRead();
      if (!mounted) return;
      ref.invalidate(caregiverNotificationsProvider);
      AppToast.show(
          context, ref.read(translateProvider)('p4CaregiverB.notifications.allCaughtUp'));
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(caregiverNotificationsProvider);
    // NOTE: AppNotification exposes `readAt` (null while unread) rather than an
    // `isRead` getter; unread is derived as `readAt == null`.
    final hasUnread =
        async.asData?.value.any((n) => n.readAt == null) ?? false;

    return AppScreen(
      title: t('p4CaregiverB.notifications.title'),
      showBack: true,
      scroll: false,
      trailing: hasUnread
          ? _MarkAllAction(
              t: t,
              busy: _marking,
              onTap: _marking ? null : _markAllRead,
            )
          : null,
      child: async.when(
        loading: () => ListView(
          children: List.generate(
            6,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: Space.md),
              child: Skeleton(height: 84),
            ),
          ),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(caregiverNotificationsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async =>
                  ref.invalidate(caregiverNotificationsProvider),
              child: ListView(
                children: [
                  const SizedBox(height: 120),
                  EmptyView(
                    icon: LucideIcons.bell,
                    title: t('p4CaregiverB.notifications.empty.title'),
                    text: t('p4CaregiverB.notifications.empty.text'),
                  ),
                ],
              ),
            );
          }
          return RefreshIndicator(
            color: context.care.brand(700),
            onRefresh: () async =>
                ref.invalidate(caregiverNotificationsProvider),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => Entrance(
                delay: Duration(milliseconds: (i < 8 ? i : 8) * 55),
                child: _NotificationCard(t: t, item: items[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Chooses an on-theme icon + accent colour for a notification by its event.
({IconData icon, Color color}) _glyphFor(BuildContext ctx, AppNotification n) {
  final c = ctx.care;
  final e = n.event.toLowerCase();
  if (e.contains('payout') || e.contains('payment') || e.contains('earning')) {
    return (icon: LucideIcons.wallet, color: c.feedback('success600'));
  }
  if (e.contains('booking') || e.contains('request')) {
    return (icon: LucideIcons.clipboardList, color: c.feedback('info600'));
  }
  if (e.contains('visit') || e.contains('schedule')) {
    return (icon: LucideIcons.calendarCheck, color: c.brand(600));
  }
  if (e.contains('review') || e.contains('rating')) {
    return (icon: LucideIcons.star, color: c.accent(600));
  }
  if (e.contains('cancel') || e.contains('declin') || e.contains('alert')) {
    return (icon: LucideIcons.triangleAlert, color: c.feedback('danger600'));
  }
  return (icon: LucideIcons.bell, color: c.brand(600));
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.t, required this.item});
  final Translate t;
  final AppNotification item;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final unread = item.readAt == null;
    final g = _glyphFor(context, item);
    return PremiumCard(
      gradient: unread
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c.brand(50), c.surface],
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: g.color.withValues(alpha: c.isDark ? 0.24 : 0.12),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(g.icon, size: 20, color: g.color),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppText(_titleFor(t, item),
                          weight: AppFontWeight.bold, maxLines: 1),
                    ),
                    if (unread) ...[
                      const SizedBox(width: Space.sm),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            color: c.brand(600), shape: BoxShape.circle),
                      ),
                    ],
                  ],
                ),
                if (item.body != null && item.body!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  AppText(item.body!,
                      variant: TypeVariant.small, color: c.textMuted, maxLines: 3),
                ],
                const SizedBox(height: Space.xs),
                Row(
                  children: [
                    Icon(LucideIcons.clock, size: 12, color: c.textMuted),
                    const SizedBox(width: 4),
                    AppText(_fmtWhen(t, item.sentAt ?? item.createdAt),
                        variant: TypeVariant.caption, color: c.textMuted),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkAllAction extends StatelessWidget {
  const _MarkAllAction({required this.t, required this.busy, required this.onTap});
  final Translate t;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Space.md, vertical: Space.sm),
        child: AppText(
            busy
                ? t('p4CaregiverB.notifications.marking')
                : t('p4CaregiverB.notifications.markAllRead'),
            variant: TypeVariant.small,
            weight: AppFontWeight.bold,
            color: c.brand(700)),
      ),
    );
  }
}
