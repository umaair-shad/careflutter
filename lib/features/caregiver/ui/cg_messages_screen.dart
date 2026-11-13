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
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/domain/chat_models.dart';
import '../../chat/ui/chat_format.dart';

/// Conversations inbox for the caregiver: one bordered card of divider-separated
/// rows, each with the counterpart's avatar, a one-line preview, the last
/// activity time and an unread badge.
class CgMessagesScreen extends ConsumerWidget {
  const CgMessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    final c = context.care;
    final async = ref.watch(conversationsProvider);

    return AppScreen(
      title: t('p4Chat.title'),
      scroll: false,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: RefreshIndicator(
        color: c.brand(700),
        onRefresh: () => ref.refresh(conversationsProvider.future),
        child: async.when(
          loading: () => ListView(
            padding: const EdgeInsets.only(top: Space.md),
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
            if (convos.isEmpty) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  const SizedBox(height: Space.xxxl),
                  _InboxEmpty(t: t),
                ],
              );
            }
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: Space.md, bottom: Space.xxl),
              children: [
                Entrance(child: _InboxCard(convos: convos, t: t)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The conversations, as one bordered surface with hairline dividers.
class _InboxCard extends StatelessWidget {
  const _InboxCard({required this.convos, required this.t});
  final List<Conversation> convos;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: c.isDark ? 0.4 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < convos.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            _ConversationRow(convo: convos[i], t: t),
          ],
        ],
      ),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({required this.convo, required this.t});
  final Conversation convo;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final unread = convo.unreadCount > 0;
    final name = convo.counterpartName.isEmpty
        ? t('p4Chat.list.conversation')
        : convo.counterpartName;

    return PressScale(
      onTap: () => context.push(
        '/chat/thread/${convo.counterpartUserId}',
        extra: convo.counterpartName,
      ),
      scale: 0.995,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
              child: Avatar(name: name, size: 48),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(name,
                      variant: TypeVariant.body,
                      weight: unread
                          ? AppFontWeight.extrabold
                          : AppFontWeight.bold,
                      maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(
                    conversationPreview(convo.lastMessage, t),
                    variant: TypeVariant.small,
                    color: unread ? c.text : c.textMuted,
                    weight: unread
                        ? AppFontWeight.semibold
                        : AppFontWeight.regular,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (convo.lastActivityAt != null)
                  AppText(
                    relativeTime(convo.lastActivityAt!, t),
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

class _InboxSkeleton extends StatelessWidget {
  const _InboxSkeleton();

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < 4; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            const Padding(
              padding: EdgeInsets.all(Space.md),
              child: Row(
                children: [
                  Skeleton(height: 48, width: 48, radius: 24),
                  SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Skeleton(height: 14, width: 130),
                        SizedBox(height: Space.sm),
                        Skeleton(height: 12, width: 200),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
