import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../../shared/widgets/notification_style.dart';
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
      ref.invalidate(caregiverUnreadNotificationsProvider);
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

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.t, required this.item});
  final Translate t;
  final AppNotification item;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final unread = item.readAt == null;
    // Same recipe as the customer notification card: category-tinted chip +
    // accent dot for unread, title and relative time inline, two-line body.
    // Previously this role had an extra timestamp row that made rows taller.
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: unread ? c.brand(50) : c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: unread ? c.brand(100) : c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NotificationCategoryIcon(event: item.event, unread: unread),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppText(_titleFor(t, item),
                          variant: TypeVariant.body,
                          weight: unread
                              ? AppFontWeight.bold
                              : AppFontWeight.semibold,
                          maxLines: 1),
                    ),
                    const SizedBox(width: Space.sm),
                    AppText(_fmtWhen(t, item.sentAt ?? item.createdAt),
                        variant: TypeVariant.caption,
                        color: c.textMuted,
                        maxLines: 1),
                  ],
                ),
                if (item.body != null && item.body!.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  AppText(item.body!,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 2),
                ],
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
            color: c.primaryText),
      ),
    );
  }
}
