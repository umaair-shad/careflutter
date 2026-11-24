import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import '../../features/auth/domain/app_role.dart';
import '../../shared/motion/press_scale.dart';
import 'app_text.dart';
import 'premium.dart';

/// The signed-in user's summary on **both** account surfaces (customer Account
/// and caregiver More). One design, one photo source, one edit affordance — the
/// only difference is the route the caller opens.
class ProfileIdentityCard extends StatelessWidget {
  const ProfileIdentityCard({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.editLabel,
    required this.onEdit,
    this.phone,
    this.email,
    this.subtitle,
    this.role,
    this.roleLabel,
  });

  final String name;
  final String? photoUrl;
  final String editLabel;
  final VoidCallback onEdit;
  final String? phone;
  final String? email;

  /// Role-specific one-liner (e.g. "My profile") shown above contact details.
  final String? subtitle;

  /// User's logged-in role & optional custom display label.
  final AppRole? role;
  final String? roleLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onEdit,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: c.shadow.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(50),
                shape: BoxShape.circle,
                border: Border.all(color: c.brand(200), width: 1.5),
              ),
              child: ClipOval(
                child: Avatar(name: name, photoUrl: photoUrl, size: 60),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(name,
                      variant: TypeVariant.title,
                      weight: AppFontWeight.extrabold,
                      maxLines: 1),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    AppText(subtitle!,
                        variant: TypeVariant.small,
                        weight: AppFontWeight.semibold,
                        color: c.brand(700),
                        maxLines: 1),
                  ],
                  if (phone?.isNotEmpty == true) ...[
                    const SizedBox(height: 2),
                    AppText(phone!,
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 1,
                        numeric: true),
                  ],
                  if (email?.isNotEmpty == true) ...[
                    const SizedBox(height: 1),
                    AppText(email!,
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        maxLines: 1),
                  ],
                  if (roleLabel != null || role != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: role == AppRole.caregiver
                            ? c.brand(50)
                            : c.surfaceMuted,
                        borderRadius: BorderRadius.circular(Radii.pill),
                        border: Border.all(
                          color: role == AppRole.caregiver
                              ? c.brand(200)
                              : c.borderStrong,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            role == AppRole.caregiver
                                ? LucideIcons.heartHandshake
                                : LucideIcons.stethoscope,
                            size: 11,
                            color: role == AppRole.caregiver
                                ? c.brand(700)
                                : c.primaryText,
                          ),
                          const SizedBox(width: 4),
                          AppText(
                            roleLabel ??
                                (role == AppRole.caregiver
                                    ? 'Caregiver'
                                    : 'Care Seeker'),
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.bold,
                            color: role == AppRole.caregiver
                                ? c.brand(700)
                                : c.primaryText,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: c.brand(100)),
              ),
              child: Tooltip(
                message: editLabel,
                child: Icon(LucideIcons.pencil, size: 18, color: c.brand(700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
