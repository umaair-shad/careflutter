import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/messages_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/care_colors.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_button.dart';
import 'app_text.dart';
import 'avatar_photo_editor.dart';
import 'premium.dart';
import 'toast.dart';

typedef PhotoPicked = Future<void> Function(XFile file);

enum _PhotoAction { update, remove }

/// The one profile-photo control used by **both** roles.
///
/// A circular avatar with a camera badge that offers Camera / Gallery, an
/// optional remove badge, and a spinner while the upload is in flight. The
/// caller owns the upload itself ([onPick] receives the compressed `XFile`);
/// this keeps the widget reusable across customer and caregiver APIs.
class PhotoPickerAvatar extends ConsumerWidget {
  const PhotoPickerAvatar({
    super.key,
    required this.name,
    required this.onPick,
    this.photoUrl,
    this.size = 88,
    this.busy = false,
    this.removeBusy = false,
    this.onRemove,
    this.onDark = false,
  });

  final String name;
  final String? photoUrl;
  final double size;
  final bool busy;

  /// Called from the web-style photo sheet, never from a badge on the avatar.
  final bool removeBusy;
  final Future<void> Function()? onRemove;

  /// Caregiver profile hero sits on a dark banner; lighten its ring/badges.
  final bool onDark;

  /// Called with the picked image. Throwing surfaces a translated toast.
  final PhotoPicked onPick;

  Future<void> _openSourceSheet(BuildContext context, WidgetRef ref) async {
    final t = ref.read(translateProvider);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: Space.sm),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: ctx.care.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: Space.sm),
            ListTile(
              leading: const Icon(LucideIcons.camera),
              title: AppText(t('common.photo.camera')),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image),
              title: AppText(t('common.photo.gallery')),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final x = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      if (x == null) return;
      if (!context.mounted) return;
      // Frame the photo in a circular crop so the avatar always looks right.
      final cropped = await cropAvatar(context, x);
      if (cropped == null) return;
      if (!context.mounted) return;
      await onPick(cropped);
    } catch (_) {
      if (context.mounted) {
        AppToast.show(context, t('common.photo.error'), error: true);
      }
    }
  }

  /// Mirrors the web PhotoPicker: the camera badge always opens the file
  /// picker, but an existing photo first offers Update / Remove in one sheet.
  /// No trash icon sits on the avatar itself.
  Future<void> _openManageSheet(BuildContext context, WidgetRef ref) async {
    if (photoUrl == null || photoUrl!.isEmpty || onRemove == null) {
      await _openSourceSheet(context, ref);
      return;
    }
    final t = ref.read(translateProvider);
    final action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      backgroundColor: context.care.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              Space.lg, Space.sm, Space.lg, Space.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ctx.care.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              AppText(
                t('common.photo.manageTitle'),
                variant: TypeVariant.title,
                weight: AppFontWeight.bold,
              ),
              const SizedBox(height: Space.xs),
              AppText(
                t('common.photo.manageDescription'),
                color: ctx.care.textMuted,
              ),
              const SizedBox(height: Space.lg),
              AppButton(
                label: t('common.photo.cancel'),
                variant: ButtonVariant.ghost,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              const SizedBox(height: Space.sm),
              AppButton(
                label: t('common.photo.removeAction'),
                icon: LucideIcons.trash2,
                variant: ButtonVariant.danger,
                loading: removeBusy,
                onPressed: removeBusy
                    ? null
                    : () => Navigator.of(ctx).pop(_PhotoAction.remove),
              ),
              const SizedBox(height: Space.sm),
              AppButton(
                label: t('common.photo.updateAction'),
                icon: LucideIcons.camera,
                onPressed: () => Navigator.of(ctx).pop(_PhotoAction.update),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == _PhotoAction.update) {
      await _openSourceSheet(context, ref);
    } else {
      await onRemove!();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final ring = onDark ? Colors.white.withValues(alpha: 0.85) : c.brand(300);
    final badge = onDark ? CareColors.brandFixed(700) : c.brand(600);
    final badgeRing = onDark ? Colors.white : c.surface;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GestureDetector(
            onTap: photoUrl == null || photoUrl!.isEmpty
                ? null
                : () => openAvatarViewer(context, photoUrl: photoUrl!, name: name),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ring, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: c.shadow.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipOval(
                child: Avatar(
                  name: name,
                  photoUrl: photoUrl,
                  size: size - 4,
                  onDark: onDark,
                ),
              ),
            ),
          ),
          if (busy)
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                    color: Color(0x33000000), shape: BoxShape.circle),
                child: const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.4, color: Colors.white),
                  ),
                ),
              ),
            ),
          Positioned(
            right: -2,
            bottom: -2,
            child: GestureDetector(
              onTap: busy || removeBusy
                  ? null
                  : () => _openManageSheet(context, ref),
              child: Tooltip(
                message: photoUrl == null || photoUrl!.isEmpty
                    ? t('common.photo.add')
                    : t('common.photo.change'),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: badge,
                    shape: BoxShape.circle,
                    border: Border.all(color: badgeRing, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(LucideIcons.camera,
                      size: 14, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
