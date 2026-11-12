import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_text.dart';
import '../domain/chat_models.dart';
import 'chat_format.dart';

/// One chat bubble: mine-right (brand) / theirs-left (surface). Renders text,
/// inline media, a reply preview, reaction chips and (for my messages) read
/// ticks. Long-press opens the reaction / action menu.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.currentUserId,
    required this.onLongPress,
    required this.onReact,
    required this.t,
    this.onImageTap,
  });

  final ChatMessage message;
  final bool isMine;
  final String? currentUserId;
  final VoidCallback onLongPress;
  final ValueChanged<String> onReact;
  final Translate t;
  final VoidCallback? onImageTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final bg = isMine ? c.primary : c.surface;
    final fg = isMine ? c.onPrimary : c.text;
    final subFg = isMine ? c.onPrimary.withValues(alpha: 0.8) : c.textMuted;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Column(
        crossAxisAlignment:
            isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onLongPress: onLongPress,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.76,
              ),
              padding: message.type == MessageType.image && !message.isDeleted
                  ? const EdgeInsets.all(Space.xs)
                  : const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: Space.sm),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(Radii.lg),
                  topRight: const Radius.circular(Radii.lg),
                  bottomLeft: Radius.circular(isMine ? Radii.lg : 6),
                  bottomRight: Radius.circular(isMine ? 6 : Radii.lg),
                ),
                border: isMine ? null : Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.replyTo != null)
                    _ReplyPreviewBlock(message.replyTo!, isMine: isMine, t: t),
                  _content(context, fg, subFg),
                  const SizedBox(height: 2),
                  _meta(context, subFg),
                ],
              ),
            ),
          ),
          if (message.reactions.isNotEmpty)
            _Reactions(
              reactions: message.reactions,
              currentUserId: currentUserId,
              onReact: onReact,
            ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Color fg, Color subFg) {
    final c = context.care;

    if (message.isDeleted) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.ban, size: 14, color: subFg),
          const SizedBox(width: Space.xs),
          AppText(t('p4Chat.bubble.deleted'),
              variant: TypeVariant.small, color: subFg),
        ],
      );
    }

    switch (message.type) {
      case MessageType.text:
        return AppText(message.body ?? '',
            variant: TypeVariant.body, color: fg);

      case MessageType.image:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            PressScale(
              onTap: onImageTap,
              scale: 0.99,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.md),
                child: message.url == null
                    ? _mediaFallback(c, LucideIcons.image)
                    : Image.network(
                        message.url!,
                        fit: BoxFit.cover,
                        loadingBuilder: (ctx, child, progress) => progress == null
                            ? child
                            : _mediaFallback(c, LucideIcons.image),
                        errorBuilder: (ctx, _, _) =>
                            _mediaFallback(c, LucideIcons.imageOff),
                      ),
              ),
            ),
            if ((message.body ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(
                    top: Space.xs, left: Space.xs, right: Space.xs),
                child: AppText(message.body!,
                    variant: TypeVariant.body, color: fg),
              ),
          ],
        );

      case MessageType.file:
        return _FileRow(
          icon: LucideIcons.fileText,
          title: t('p4Chat.bubble.document'),
          subtitle: formatBytes(message.sizeBytes),
          fg: fg,
          subFg: subFg,
          caption: message.body,
        );

      case MessageType.voice:
        return _FileRow(
          icon: LucideIcons.mic,
          title: t('p4Chat.bubble.voice'),
          subtitle: formatBytes(message.sizeBytes),
          fg: fg,
          subFg: subFg,
          caption: message.body,
          leadingPlay: true,
        );
    }
  }

  Widget _mediaFallback(CareColors c, IconData icon) => Container(
        width: 200,
        height: 150,
        alignment: Alignment.center,
        color: c.surfaceMuted,
        child: Icon(icon, color: c.textMuted, size: 32),
      );

  Widget _meta(BuildContext context, Color subFg) {
    final time = message.createdAt == null ? '' : clockTime(message.createdAt!);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (message.editedAt != null && !message.isDeleted) ...[
          AppText(t('p4Chat.bubble.edited'),
              variant: TypeVariant.caption, color: subFg),
          const SizedBox(width: Space.xs),
        ],
        AppText(time, variant: TypeVariant.caption, color: subFg, numeric: true),
        if (isMine && !message.isDeleted) ...[
          const SizedBox(width: 3),
          Icon(
            message.isRead ? LucideIcons.checkCheck : LucideIcons.check,
            size: 14,
            color: subFg,
          ),
        ],
      ],
    );
  }
}

class _ReplyPreviewBlock extends StatelessWidget {
  const _ReplyPreviewBlock(this.reply, {required this.isMine, required this.t});
  final ReplyPreview reply;
  final bool isMine;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final onBrand = isMine ? c.onPrimary : c.text;
    final accent = isMine ? c.onPrimary.withValues(alpha: 0.6) : c.primary;
    final preview = reply.isDeleted
        ? t('p4Chat.bubble.deleted')
        : switch (reply.type) {
            MessageType.image => t('p4Chat.media.photo'),
            MessageType.file => t('p4Chat.media.file'),
            MessageType.voice => t('p4Chat.media.voice'),
            MessageType.text => reply.body ?? '',
          };
    return Container(
      margin: const EdgeInsets.only(bottom: Space.xs),
      padding: const EdgeInsets.fromLTRB(Space.sm, Space.xs, Space.sm, Space.xs),
      decoration: BoxDecoration(
        color: (isMine ? c.onPrimary : c.text).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: AppText(
        preview,
        variant: TypeVariant.small,
        color: onBrand.withValues(alpha: 0.85),
        maxLines: 2,
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.fg,
    required this.subFg,
    this.caption,
    this.leadingPlay = false,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Color fg;
  final Color subFg;
  final String? caption;
  final bool leadingPlay;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(leadingPlay ? LucideIcons.play : icon, size: 22, color: fg),
            const SizedBox(width: Space.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(title,
                    variant: TypeVariant.small, weight: AppFontWeight.semibold, color: fg),
                if (subtitle.isNotEmpty)
                  AppText(subtitle, variant: TypeVariant.caption, color: subFg),
              ],
            ),
          ],
        ),
        if ((caption ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: AppText(caption!, variant: TypeVariant.body, color: fg),
          ),
      ],
    );
  }
}

class _Reactions extends StatelessWidget {
  const _Reactions({
    required this.reactions,
    required this.currentUserId,
    required this.onReact,
  });
  final List<MessageReaction> reactions;
  final String? currentUserId;
  final ValueChanged<String> onReact;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    // Group by emoji with counts + whether I reacted.
    final counts = <String, int>{};
    final mine = <String>{};
    for (final r in reactions) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
      if (currentUserId != null && r.userId == currentUserId) mine.add(r.emoji);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: Space.xs,
        children: [
          for (final entry in counts.entries)
            PressScale(
              onTap: () => onReact(entry.key),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: mine.contains(entry.key) ? c.primarySoft : c.surfaceMuted,
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(
                    color: mine.contains(entry.key) ? c.primary : c.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(entry.key, style: const TextStyle(fontSize: 13)),
                    if (entry.value > 1) ...[
                      const SizedBox(width: 3),
                      AppText('${entry.value}',
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          numeric: true),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
