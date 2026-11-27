import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_button.dart';
import 'app_text.dart';

/// A section title with an optional trailing action (e.g. "See all").
class SectionHeader extends StatelessWidget {
  const SectionHeader(
      {super.key, required this.title, this.action, this.bottomPadding = Space.md});
  final String title;
  final Widget? action;

  /// Gap below the title before its content. Screens with tight vertical rhythm
  /// (e.g. the customer home) can pass [Space.sm] so cards follow closely.
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: Row(
        children: [
          Expanded(
            child: AppText(title,
                variant: TypeVariant.title, weight: AppFontWeight.bold),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Shimmering placeholder block for loading states.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 16, this.width, this.radius = 12});
  final double height;
  final double? width;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
      child: Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Friendly empty state.
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.title,
    this.text,
    this.icon = LucideIcons.inbox,
    this.action,
  });
  final String title;
  final String? text;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
            child: Icon(icon, color: c.brand(600), size: 30),
          ),
          const SizedBox(height: Space.md),
          AppText(title,
              variant: TypeVariant.lead,
              weight: AppFontWeight.bold,
              align: TextAlign.center),
          if (text != null) ...[
            const SizedBox(height: Space.xs),
            AppText(text!, color: c.textMuted, align: TextAlign.center),
          ],
          if (action != null) ...[
            const SizedBox(height: Space.lg),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Clean, human-friendly error state for offline, server-down, and API errors.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final apiErr = error is ApiError ? error as ApiError : null;
    final raw = error.toString().toLowerCase();
    final isOffline = (apiErr != null && apiErr.status == 0) ||
        raw.contains('socketexception') ||
        raw.contains('failed host lookup') ||
        raw.contains('connection errored') ||
        raw.contains('cannot reach the server');
    final isServerDown = (apiErr != null && apiErr.status >= 500) ||
        raw.contains('timeout') ||
        raw.contains('502') ||
        raw.contains('503') ||
        raw.contains('504');

    final IconData icon;
    final String title;
    final String subtitle;
    final Color iconBg;
    final Color iconFg;

    if (isOffline) {
      icon = LucideIcons.wifiOff;
      title = 'No internet connection';
      subtitle = 'Check your Wi-Fi or mobile data and try again.';
      iconBg = c.accent(50);
      iconFg = c.accent(700);
    } else if (isServerDown) {
      icon = LucideIcons.serverOff;
      title = 'Server unavailable';
      subtitle =
          'We couldn\'t reach CareSaath right now. Please try again in a moment.';
      iconBg = c.dangerSoft;
      iconFg = c.feedback('danger700');
    } else {
      icon = LucideIcons.circleAlert;
      title = 'Something went wrong';
      subtitle = (apiErr != null && apiErr.message.trim().isNotEmpty)
          ? apiErr.message
          : 'Unable to load this right now. Please try again.';
      iconBg = c.surfaceMuted;
      iconFg = c.textMuted;
    }

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.xl,
          Space.lg,
          Space.lg,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: Space.lg,
            vertical: Space.xl,
          ),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.xl),
            border: Border.all(color: c.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: c.isDark ? 0.16 : 0.04),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconFg, size: 28),
              ),
              const SizedBox(height: Space.md),
              AppText(
                title,
                variant: TypeVariant.lead,
                weight: AppFontWeight.extrabold,
                align: TextAlign.center,
              ),
              const SizedBox(height: Space.xs),
              AppText(
                subtitle,
                variant: TypeVariant.small,
                color: c.textMuted,
                align: TextAlign.center,
              ),
              if (onRetry != null) ...[
                const SizedBox(height: Space.lg),
                AppButton(
                  label: 'Retry',
                  icon: LucideIcons.refreshCw,
                  variant: ButtonVariant.primary,
                  onPressed: onRetry,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
