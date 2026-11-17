import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../data/chat_uploads.dart';
import '../domain/chat_models.dart';
import '../domain/upload_task.dart';
import 'chat_format.dart';
import 'chat_media.dart';

/// An outgoing media message that is still uploading.
///
/// It looks like the bubble it is about to become, with a determinate ring over
/// the thumbnail and the three controls the user needs: pause, resume and
/// cancel. All state lives in [chatUploadsProvider], so scrolling away and back
/// shows the same progress.
class UploadBubble extends ConsumerWidget {
  const UploadBubble({super.key, required this.task});

  final UploadTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final uploads = ref.read(chatUploadsProvider.notifier);

    final fg = Colors.white;
    final subFg = Colors.white.withValues(alpha: 0.7);
    final withThumb =
        task.kind == MessageType.image || task.isVideo;

    Future<void> confirmCancel() async {
      final yes = await showAppSheet<bool>(
        context: context,
        title: t('mobile.chat.cancelUploadTitle'),
        subtitle: t('mobile.chat.cancelUploadBody'),
        body: (_) => const SizedBox.shrink(),
        actions: (sheetCtx) => Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(sheetCtx, false),
                child: AppText(t('mobile.chat.keepUploading'),
                    weight: AppFontWeight.bold, color: c.primaryText),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: c.danger),
                onPressed: () => Navigator.pop(sheetCtx, true),
                child: AppText(t('mobile.chat.cancelUpload'),
                    weight: AppFontWeight.bold, color: Colors.white),
              ),
            ),
          ],
        ),
      );
      if (yes == true) uploads.cancel(task.id);
    }

    void primary() {
      switch (task.status) {
        case UploadStatus.uploading:
          uploads.pause(task.id);
        case UploadStatus.paused:
        case UploadStatus.failed:
          uploads.resume(task.id);
        case UploadStatus.completing:
        case UploadStatus.confirming:
          break;
      }
    }

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * kBubbleMaxWidthFactor,
      ),
      padding: withThumb
          ? const EdgeInsets.all(Space.xs)
          : const EdgeInsets.symmetric(
              horizontal: Space.md, vertical: Space.sm),
      decoration: chatBubbleDecoration(c, isMine: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (withThumb)
            _Thumb(
              task: task,
              onPrimary: primary,
              onCancel: confirmCancel,
              t: t,
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ProgressControl(
                  task: task,
                  onTap: primary,
                  onDark: true,
                  t: t,
                ),
                const SizedBox(width: Space.sm),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        task.kind == MessageType.voice
                            ? t('mobile.chat.voice')
                            : t('mobile.chat.document'),
                        variant: TypeVariant.small,
                        weight: AppFontWeight.semibold,
                        color: fg,
                        maxLines: 1,
                      ),
                      AppText(_statusLine(task, t),
                          variant: TypeVariant.caption,
                          color: subFg,
                          maxLines: 1),
                    ],
                  ),
                ),
                const SizedBox(width: Space.xs),
                _CancelAction(onTap: confirmCancel, onDark: true, t: t),
              ],
            ),
          if ((task.caption ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(
                  top: Space.xs, left: Space.xs, right: Space.xs),
              child: AppText(task.caption!,
                  variant: TypeVariant.body, color: fg),
            ),
          if (withThumb)
            Padding(
              padding: const EdgeInsets.only(
                  top: 3, left: Space.xs, right: Space.xs),
              child: AppText(_statusLine(task, t),
                  variant: TypeVariant.caption, color: subFg, maxLines: 1),
            ),
        ],
      ),
    );
  }
}

String _statusLine(UploadTask task, Translate t) => switch (task.status) {
      UploadStatus.uploading => t('mobile.chat.uploading', {
          'done': formatBytes(task.sentBytes),
          'total': formatBytes(task.totalBytes),
        }),
      UploadStatus.paused => t('mobile.chat.paused', {
          'done': formatBytes(task.sentBytes),
          'total': formatBytes(task.totalBytes),
        }),
      UploadStatus.completing => t('mobile.chat.sending'),
      UploadStatus.confirming => t('mobile.chat.sending'),
      UploadStatus.failed => t('mobile.chat.failed'),
    };

/// The local picture / video still, with the progress ring over it and a cancel
/// action in the corner.
class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.task,
    required this.onPrimary,
    required this.onCancel,
    required this.t,
  });

  final UploadTask task;
  final VoidCallback onPrimary;
  final VoidCallback onCancel;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.md + 2),
      child: SizedBox(
        width: kChatMediaThumbWidth,
        height: kChatMediaThumbHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (task.isImage)
              Image.memory(
                task.bytes,
                fit: BoxFit.cover,
                cacheWidth: kChatMediaThumbWidth.toInt() * 2,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) =>
                    ColoredBox(color: c.brand(900)),
              )
            else
              ColoredBox(
                color: c.brand(900),
                child: Center(
                  child: Icon(LucideIcons.film,
                      size: 30, color: Colors.white.withValues(alpha: 0.6)),
                ),
              ),
            // Scrim so the ring and the icons stay legible over any picture.
            ColoredBox(color: Colors.black.withValues(alpha: 0.35)),
            Center(
              child: _ProgressControl(
                task: task,
                onTap: onPrimary,
                onDark: true,
                large: true,
                t: t,
              ),
            ),
            PositionedDirectional(
              top: 0,
              end: 0,
              child: _CancelAction(onTap: onCancel, onDark: true, t: t),
            ),
          ],
        ),
      ),
    );
  }
}

/// A determinate ring wrapped round the pause / resume / retry icon.
class _ProgressControl extends StatelessWidget {
  const _ProgressControl({
    required this.task,
    required this.onTap,
    required this.onDark,
    required this.t,
    this.large = false,
  });

  final UploadTask task;
  final VoidCallback onTap;
  final bool onDark;
  final bool large;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final size = large ? 52.0 : kMediaControl;
    final tint = onDark ? Colors.white : c.brand(700);
    final (icon, label) = switch (task.status) {
      UploadStatus.uploading => (LucideIcons.pause, t('mobile.chat.pause')),
      UploadStatus.paused => (LucideIcons.play, t('mobile.chat.resume')),
      UploadStatus.failed => (
          LucideIcons.rotateCw,
          t('mobile.chat.resume'),
        ),
      UploadStatus.completing => (LucideIcons.check, t('mobile.chat.sending')),
      UploadStatus.confirming => (LucideIcons.check, t('mobile.chat.sending')),
    };
    final busy = task.status == UploadStatus.completing ||
        task.status == UploadStatus.confirming;

    return Semantics(
      button: !busy,
      label: label,
      child: InkWell(
        onTap: busy ? null : onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size < kMediaControl ? kMediaControl : size,
          height: size < kMediaControl ? kMediaControl : size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: size - 4,
                height: size - 4,
                child: CircularProgressIndicator(
                  value: busy ? null : task.progress,
                  strokeWidth: 2.6,
                  color: tint,
                  backgroundColor:
                      (onDark ? Colors.white : c.borderStrong)
                          .withValues(alpha: onDark ? 0.28 : 1),
                ),
              ),
              Icon(icon, size: large ? 20 : 17, color: tint),
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelAction extends StatelessWidget {
  const _CancelAction({
    required this.onTap,
    required this.onDark,
    required this.t,
  });

  final VoidCallback onTap;
  final bool onDark;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Semantics(
      button: true,
      label: t('mobile.chat.cancelUpload'),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: kMediaControl,
          height: kMediaControl,
          child: Center(
            child: Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: onDark
                    ? Colors.black.withValues(alpha: 0.42)
                    : c.surfaceMuted,
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.x,
                  size: 15, color: onDark ? Colors.white : c.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}
