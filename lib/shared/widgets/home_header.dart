import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';
import 'logo.dart';
import 'theme_toggle.dart';

/// The single home header for BOTH roles (customer + caregiver).
///
/// Same chrome, same controls, same spacing everywhere:
///   logo · wordmark · theme · language · notifications
///
/// There is deliberately no profile avatar here — profile lives in the
/// Account / More tab and in the dedicated profile screen.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.greeting,
    required this.name,
    required this.subtitle,
    required this.notificationRoute,
    this.unreadCount = 0,
    this.topPadding = 0,
    this.themeTooltip,
    this.languageTooltip,
    this.notificationsTooltip,
  });

  final String greeting;
  final String name;
  final String subtitle;
  final String notificationRoute;

  /// Unread in-app notifications. `0` hides the badge entirely.
  final int unreadCount;

  /// `MediaQuery.padding.top` — the header paints under the status bar.
  final double topPadding;

  final String? themeTooltip;
  final String? languageTooltip;
  final String? notificationsTooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.isDark ? kLightStatusBar : kDarkStatusBar,
      child: ClipRRect(
        borderRadius:
            const BorderRadius.vertical(bottom: Radius.circular(28)),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [c.headerBg, c.headerBgEnd],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              // Soft brand blobs — kept identical for both roles.
              Positioned(
                  right: -40,
                  top: -50,
                  child: _Blob(color: c.headerBlob, size: 170)),
              Positioned(
                  right: 40,
                  bottom: -70,
                  child: _Blob(
                      color: c.headerBlob.withValues(alpha: 0.65), size: 140)),
              Padding(
                padding: EdgeInsets.fromLTRB(
                    Space.lg, topPadding + Space.md, Space.lg, Space.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        LogoMark(
                          size: 34,
                          variant: c.isDark
                              ? LogoVariant.onDark
                              : LogoVariant.onLight,
                        ),
                        const SizedBox(width: Space.sm),
                        Wordmark(size: 21, light: c.isDark),
                        const Spacer(),
                        ThemeToggle(tooltip: themeTooltip),
                        const SizedBox(width: Space.xs + 2),
                        LangToggle(tooltip: languageTooltip),
                        const SizedBox(width: Space.xs + 2),
                        _NotificationButton(
                          count: unreadCount,
                          route: notificationRoute,
                          tooltip: notificationsTooltip,
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.xl),
                    AppText('$greeting,',
                        variant: TypeVariant.title,
                        weight: AppFontWeight.regular,
                        color: c.headerMuted,
                        maxLines: 2),
                    if (name.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      AppText(name,
                          variant: TypeVariant.h1,
                          weight: AppFontWeight.extrabold,
                          color: c.headerOn,
                          maxLines: 2),
                    ],
                    const SizedBox(height: Space.xs),
                    AppText(subtitle,
                        variant: TypeVariant.small,
                        color: c.headerMuted,
                        maxLines: null),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

/// Shared bell with a single, consistent unread treatment: a solid tinted
/// badge with the count (not a bare dot on one role and a count on the other).
class _NotificationButton extends StatelessWidget {
  const _NotificationButton({
    required this.count,
    required this.route,
    this.tooltip,
  });

  final int count;
  final String route;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return HeaderControl(
      tooltip: tooltip,
      semanticLabel: tooltip ??
          (count > 0 ? 'Notifications, $count unread' : 'Notifications'),
      onTap: () => context.push(route),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(LucideIcons.bell, size: 20, color: c.headerOn),
          if (count > 0)
            Positioned(
              right: -8,
              top: -8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                decoration: BoxDecoration(
                  color: c.headerBadge,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.headerBg, width: 1.5),
                ),
                child: Center(
                  child: Text(
                    count > 9 ? '9+' : '$count',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: kFontFamily,
                      fontSize: 9,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: c.headerBadgeText,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
