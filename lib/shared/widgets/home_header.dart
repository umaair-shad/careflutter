import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';
import 'logo.dart';
import '../motion/press_scale.dart';

/// The single home header for BOTH roles (customer + caregiver).
///
/// Same chrome, same controls, same spacing everywhere:
///   logo · wordmark · [optional trailingAction] · rounded notification bell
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
    this.trailingAction,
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

  /// Optional pill control shown left of the notification bell (e.g. address picker).
  final Widget? trailingAction;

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
                          size: 32,
                          variant: c.isDark
                              ? LogoVariant.onDark
                              : LogoVariant.onLight,
                        ),
                        const SizedBox(width: 6),
                        Wordmark(size: 19, light: c.isDark),
                        const SizedBox(width: Space.sm),
                        if (trailingAction != null) ...[
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: trailingAction!,
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                        ] else
                          const Spacer(),
                        _NotificationButton(
                          count: unreadCount,
                          route: notificationRoute,
                          tooltip: notificationsTooltip,
                        ),
                      ],
                    ),
                    if (greeting.trim().isNotEmpty || name.isNotEmpty)
                      const SizedBox(height: Space.lg),
                    if (greeting.trim().isNotEmpty)
                      AppText('$greeting,',
                          variant: TypeVariant.title,
                          weight: AppFontWeight.regular,
                          color: c.headerMuted,
                          maxLines: 2),
                    if (name.isNotEmpty) ...[
                      if (greeting.trim().isNotEmpty) const SizedBox(height: 2),
                      AppText(name,
                          variant: TypeVariant.h1,
                          weight: AppFontWeight.extrabold,
                          color: c.headerOn,
                          maxLines: 2),
                    ],
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: Space.xs),
                      AppText(subtitle,
                          variant: TypeVariant.small,
                          color: c.headerMuted,
                          maxLines: null),
                    ],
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

/// Shared bell with a rounded circular surface and unread count badge.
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
    final button = PressScale(
      onTap: () => context.push(route),
      child: Semantics(
        button: true,
        label: tooltip ??
            (count > 0 ? 'Notifications, $count unread' : 'Notifications'),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.isDark ? c.headerControl : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: c.isDark
                  ? c.headerControlBorder
                  : c.border.withValues(alpha: 0.7),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: c.isDark ? 0.2 : 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(LucideIcons.bell, size: 19, color: c.headerOn),
              if (count > 0)
                Positioned(
                  right: -6,
                  top: -6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    constraints:
                        const BoxConstraints(minWidth: 17, minHeight: 17),
                    decoration: BoxDecoration(
                      color: c.headerBadge,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: c.isDark ? c.headerBg : Colors.white,
                          width: 1.5),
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
        ),
      ),
    );
    if (tooltip == null || tooltip!.isEmpty) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
