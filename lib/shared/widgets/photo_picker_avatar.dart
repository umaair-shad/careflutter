import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/i18n/messages_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/care_colors.dart';
import '../../core/theme/spacing.dart';
import 'app_text.dart';
import 'premium.dart';
import 'toast.dart';

typedef PhotoPicked = Future<void> Function(XFile file);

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
    this.showRemove = false,
    this.removeBusy = false,
    this.onRemove,
    this.onDark = false,
  });

  final String name;
  final String? photoUrl;
  final double size;
  final bool busy;

  /// Only show the trash badge when there is actually a photo to remove.
  final bool showRemove;
  final bool removeBusy;
  final VoidCallback? onRemove;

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
      await onPick(x);
    } catch (_) {
      if (context.mounted) {
        AppToast.show(context, t('common.photo.error'), error: true);
      }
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
          Container(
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
              onTap: busy ? null : () => _openSourceSheet(context, ref),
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
          if (showRemove && onRemove != null)
            Positioned(
              left: -2,
              bottom: -2,
              child: GestureDetector(
                onTap: removeBusy ? null : onRemove,
                child: Tooltip(
                  message: t('common.photo.remove'),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: c.danger,
                      shape: BoxShape.circle,
                      border: Border.all(color: badgeRing, width: 2),
                    ),
                    child: removeBusy
                        ? const Center(
                            child: SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            ),
                          )
                        : const Icon(LucideIcons.trash2,
                            size: 13, color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
