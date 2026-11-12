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
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/states.dart';
import '../data/chat_providers.dart';
import '../domain/chat_models.dart';
import 'chat_format.dart';

/// The conversations inbox, shared by the customer and caregiver Messages tabs.
/// Pull-to-refresh, unread badges, media-aware previews; a tap pushes the
/// thread route.
class ConversationsList extends ConsumerWidget {
  const ConversationsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(conversationsProvider);
    final t = ref.watch(translateProvider);

    return RefreshIndicator(
      onRefresh: () => ref.refresh(conversationsProvider.future),
      child: async.when(
        loading: () => ListView(
          children: const [
            SizedBox(height: Space.md),
            _RowSkeleton(),
            _RowSkeleton(),
            _RowSkeleton(),
          ],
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
          if (convos.isEmpty) {
            return ListView(
              children: [
                const SizedBox(height: Space.xxxl),
                EmptyView(
                  icon: LucideIcons.messageSquare,
                  title: t('p4Chat.list.empty.title'),
                  text: t('p4Chat.list.empty.text'),
                ),
              ],
            );
          }
          return ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            itemCount: convos.length,
            separatorBuilder: (_, _) => const SizedBox(height: Space.xs),
            itemBuilder: (_, i) => _ConversationTile(convos[i], t),
          );
        },
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile(this.convo, this.t);
  final Conversation convo;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final unread = convo.unreadCount > 0;

    return PressScale(
      onTap: () => context.push(
        '/chat/thread/${convo.counterpartUserId}',
        extra: convo.counterpartName,
      ),
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: Space.md, vertical: Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: c.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Avatar(name: convo.counterpartName),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppText(
                          convo.counterpartName.isEmpty
                              ? t('p4Chat.list.conversation')
                              : convo.counterpartName,
                          variant: TypeVariant.body,
                          weight: AppFontWeight.bold,
                          maxLines: 1,
                        ),
                      ),
                      if (convo.lastActivityAt != null) ...[
                        const SizedBox(width: Space.sm),
                        AppText(
                          relativeTime(convo.lastActivityAt!, t),
                          variant: TypeVariant.caption,
                          color: unread ? c.primaryText : c.textMuted,
                          weight: unread
                              ? AppFontWeight.semibold
                              : AppFontWeight.regular,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  Row(
                    children: [
                      Expanded(
                        child: AppText(
                          conversationPreview(convo.lastMessage, t),
                          variant: TypeVariant.small,
                          color: unread ? c.text : c.textMuted,
                          weight: unread
                              ? AppFontWeight.semibold
                              : AppFontWeight.regular,
                          maxLines: 1,
                        ),
                      ),
                      if (unread) ...[
                        const SizedBox(width: Space.sm),
                        _UnreadBadge(convo.unreadCount),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A circular initials avatar in the brand soft tint.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.size = 46});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.primarySoft,
        shape: BoxShape.circle,
      ),
      child: AppText(
        initials(name),
        variant: TypeVariant.body,
        weight: AppFontWeight.bold,
        color: c.primaryText,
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
        color: c.primary,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: AppText(
        count > 99 ? '99+' : '$count',
        variant: TypeVariant.caption,
        weight: AppFontWeight.bold,
        color: c.onPrimary,
        numeric: true,
      ),
    );
  }
}

class _RowSkeleton extends StatelessWidget {
  const _RowSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: Space.md, vertical: Space.sm),
      child: Row(
        children: [
          const Skeleton(height: 46, width: 46, radius: 23),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Skeleton(height: 14, width: 140),
                SizedBox(height: Space.sm),
                Skeleton(height: 12, width: 220),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
