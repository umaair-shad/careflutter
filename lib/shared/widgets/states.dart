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

/// Error state with retry.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final msg = error is ApiError
        ? (error as ApiError).message
        : 'Something went wrong. Please try again.';
    return Padding(
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.cloudOff, color: c.textMuted, size: 40),
          const SizedBox(height: Space.md),
          AppText(msg, color: c.textMuted, align: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: Space.lg),
            AppButton(
                label: 'Try again',
                variant: ButtonVariant.secondary,
                icon: LucideIcons.refreshCw,
                onPressed: onRetry),
          ],
        ],
      ),
    );
  }
}
