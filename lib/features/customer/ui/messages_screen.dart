import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_search_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/domain/chat_models.dart';
import '../../chat/ui/chat_format.dart';

/// Conversations inbox for the customer: distinct individual conversation cards,
/// each with the counterpart's avatar, a one-line preview, the timestamp
/// and an unread badge.
class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final async = ref.watch(conversationsProvider);

    return AppScreen(
      title: t('p4Chat.title'),
      scroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSearchField(
            controller: _searchCtrl,
            hint: t('p4Chat.searchHintCustomer'),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: Space.md),
          Expanded(
            child: RefreshIndicator(
              color: c.brand(700),
              onRefresh: () => ref.refresh(conversationsProvider.future),
              child: async.when(
                loading: () => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: Space.xxl),
                  children: const [_InboxSkeleton()],
                ),
                error: (e, _) => ListView(
                  children: [
                    const SizedBox(height: Space.xxxl),
                    ErrorView(
                      error: e,
                      onRetry: () => ref.invalidate(conversationsProvider),
                    ),
                  ],
                ),
                data: (convos) {
                  final q = _query.trim().toLowerCase();
                  final filtered = convos.where((item) {
                    if (q.isEmpty) return true;
                    return item.counterpartName.toLowerCase().contains(q) ||
                        (item.lastMessage?.body ?? '').toLowerCase().contains(q);
                  }).toList();

                  if (filtered.isEmpty) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: Space.xxxl),
                        _InboxEmpty(t: t),
                      ],
                    );
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: Space.xxl),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: Space.md),
                    itemBuilder: (context, i) => Entrance(
                      delay: Duration(milliseconds: 35 * (i.clamp(0, 8))),
                      child: _ConversationCard(convo: filtered[i], t: t),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Formats the conversation timestamp:
/// - Today: "10:30 AM"
/// - Yesterday: "Yesterday" (localized)
/// - Older: Relative time ("2d", "Jan 4")
String _formatTimestamp(DateTime at, Translate t) {
  final local = at.toLocal();
  final now = DateTime.now();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) {
    final hour = local.hour == 0 ? 12 : (local.hour > 12 ? local.hour - 12 : local.hour);
    final minute = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $ampm';
  }
  if (diff == 1) {
    return t('labels.time.yesterday');
  }
  return relativeTime(local, t);
}

/// Distinct, individual conversation card with clean elevated surface styling.
class _ConversationCard extends ConsumerWidget {
  const _ConversationCard({required this.convo, required this.t});
  final Conversation convo;
  final Translate t;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final unread = convo.unreadCount > 0;
    final name = convo.counterpartName.isEmpty
        ? t('p4Chat.list.conversation')
        : convo.counterpartName;
    // If the backend summary had no text message yet, inspect the thread's
    // latest item so recent voice call logs surface in the inbox preview too.
    final fallbackLatest = convo.lastMessage == null
        ? ref
            .watch(conversationMessagesProvider(convo.counterpartUserId))
            .value
            ?.items
            .firstOrNull
        : null;
    final latest = convo.lastMessage ?? fallbackLatest;
    final isCallPreview = latest?.isCall ?? false;
    final activityAt = latest?.createdAt ?? convo.lastActivityAt;

    return PressScale(
      onTap: () => context.push(
        '/chat/thread/${convo.counterpartUserId}',
        extra: convo.counterpartName,
      ),
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.xl),
          border: Border.all(
            color: unread ? c.brand(300) : c.border,
            width: unread ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isDark ? 0.22 : 0.04),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Avatar(
              name: name,
              photoUrl: convo.counterpartPhotoUrl,
              size: 48,
              colorful: true,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    name,
                    variant: TypeVariant.body,
                    weight: unread
                        ? AppFontWeight.extrabold
                        : AppFontWeight.bold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (isCallPreview) ...[
                        Icon(
                          LucideIcons.phone,
                          size: 13,
                          color: (latest?.callStatus == 'MISSED' ||
                                  latest?.callStatus == 'DECLINED')
                              ? c.feedback('danger600')
                              : c.brand(700),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: AppText(
                          conversationPreview(latest, t),
                          variant: TypeVariant.small,
                          color: unread ? c.text : c.textMuted,
                          weight: unread
                              ? AppFontWeight.bold
                              : AppFontWeight.regular,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (activityAt != null)
                  AppText(
                    _formatTimestamp(activityAt, t),
                    variant: TypeVariant.caption,
                    weight: unread
                        ? AppFontWeight.bold
                        : AppFontWeight.regular,
                    color: unread ? c.brand(700) : c.textMuted,
                    maxLines: 1,
                  ),
                if (unread) ...[
                  const SizedBox(height: 5),
                  _UnreadBadge(convo.unreadCount),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge(this.count);
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.brand(700),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: AppText(
        count > 99 ? '99+' : '$count',
        variant: TypeVariant.caption,
        weight: AppFontWeight.bold,
        color: Colors.white,
        numeric: true,
      ),
    );
  }
}

/// Nothing to show yet — a mint disc, a bold line and a muted line.
class _InboxEmpty extends StatelessWidget {
  const _InboxEmpty({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
            child: Icon(LucideIcons.messageSquare,
                size: 30, color: c.brand(700)),
          ),
          const SizedBox(height: Space.md),
          AppText(t('p4Chat.list.empty.title'),
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              align: TextAlign.center),
          const SizedBox(height: 4),
          AppText(t('p4Chat.list.empty.text'),
              variant: TypeVariant.small,
              color: c.textMuted,
              align: TextAlign.center),
        ],
      ),
    );
  }
}

/// Skeletons representing distinct conversation cards rather than a single lumped box.
class _InboxSkeleton extends StatelessWidget {
  const _InboxSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        5,
        (i) => const Padding(
          padding: EdgeInsets.only(bottom: Space.md),
          child: _ConversationCardSkeleton(),
        ),
      ),
    );
  }
}

class _ConversationCardSkeleton extends StatelessWidget {
  const _ConversationCardSkeleton();

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: c.isDark ? 0.25 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Row(
        children: [
          Skeleton(height: 48, width: 48, radius: 24),
          SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(height: 14, width: 130),
                SizedBox(height: 2),
                Skeleton(height: 12, width: 200),
              ],
            ),
          ),
          SizedBox(width: Space.sm),
          Skeleton(height: 12, width: 40),
        ],
      ),
    );
  }
}
