import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/notification.dart';

/// All of the customer's in-app (PUSH) notifications, newest first. Mirrors the
/// RN `NotificationsScreen`: a list of notification cards with an unread dot and
/// a "Mark all read" header action.
final _notificationsProvider =
    FutureProvider.autoDispose<List<AppNotification>>((ref) async {
  final res = await ref.watch(customerApiProvider).listNotifications(limit: 50);
  return res.items;
});

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _marking = false;

  Future<void> _markAllRead() async {
    if (_marking) return;
    final t = ref.read(translateProvider);
    setState(() => _marking = true);
    try {
      await ref.read(customerApiProvider).markNotificationsRead();
      ref.invalidate(_notificationsProvider);
      ref.invalidate(customerUnreadCountProvider);
      if (mounted) {
        AppToast.show(context, t('p4CustomerB.notifications.allCaughtUp'));
      }
    } catch (_) {
      if (mounted) {
        AppToast.show(context, t('p4CustomerB.notifications.updateError'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(_notificationsProvider);
    final hasUnread = async.value?.any((n) => !n.isRead) ?? false;

    return AppScreen(
      title: t('p4CustomerB.notifications.title'),
      showBack: true,
      scroll: false,
      trailing: hasUnread
          ? Padding(
              padding: const EdgeInsets.only(right: Space.sm),
              child: TextButton(
                onPressed: _marking ? null : _markAllRead,
                child: _marking
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: c.brand(700)),
                      )
                    : AppText(t('p4CustomerB.notifications.markAllRead'),
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold,
                        color: c.brand(700)),
              ),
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
        error: (e, _) =>
            ErrorView(error: e, onRetry: () => ref.invalidate(_notificationsProvider)),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: EmptyView(
                icon: LucideIcons.bell,
                title: t('p4CustomerB.notifications.emptyTitle'),
                text: t('p4CustomerB.notifications.emptyText'),
              ),
            );
          }
          return RefreshIndicator(
            color: c.brand(700),
            onRefresh: () async => ref.invalidate(_notificationsProvider),
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => Entrance(
                delay: Duration(milliseconds: 35 * (i.clamp(0, 8))),
                child: _NotificationCard(item: items[i], t: t),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item, required this.t});
  final AppNotification item;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final unread = !item.isRead;
    final title = item.title ?? _eventLabel(item.event);
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: unread ? c.brand(50) : c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: unread ? c.brand(100) : c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              // Mint icon chip; a shade stronger on an unread (mint) card so it
              // still separates from the surface behind it.
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: unread ? c.brand(100) : c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.md)),
                child: Icon(LucideIcons.bell, size: 20, color: c.brand(700)),
              ),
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
          ),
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
                      child: AppText(title,
                          weight: unread
                              ? AppFontWeight.bold
                              : AppFontWeight.semibold,
                          maxLines: 2),
                    ),
                    const SizedBox(width: Space.sm),
                    AppText(_relativeTime(t, item.createdAt),
                        variant: TypeVariant.caption, color: c.textMuted),
                  ],
                ),
                if (item.body != null && item.body!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  AppText(item.body!,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 3),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _eventLabel(String e) {
    if (e.isEmpty) return t('p4CustomerB.notifications.fallback');
    return e
        .split(RegExp(r'[._]'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }
}

String _relativeTime(Translate t, String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.isNegative) return t('p4CustomerB.notifications.justNow');
  if (diff.inMinutes < 1) return t('p4CustomerB.notifications.justNow');
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  const m = [
    'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'
  ];
  return '${d.day} ${m[d.month - 1]}';
}
