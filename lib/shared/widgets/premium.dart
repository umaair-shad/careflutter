import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/care_colors.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_text.dart';

/// A rich teal gradient header with soft decorative glows and a rounded
/// bottom — the premium replacement for a flat band. Light status-bar icons.
class GradientHeader extends StatelessWidget {
  const GradientHeader({
    super.key,
    required this.child,
    this.minHeight = 184,
    this.bottomRadius = 30,
  });

  final Widget child;
  final double minHeight;
  final double bottomRadius;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kLightStatusBar,
      child: ClipRRect(
        borderRadius:
            BorderRadius.vertical(bottom: Radius.circular(bottomRadius)),
        child: Container(
          constraints: BoxConstraints(minHeight: minHeight),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              // Always the deep teal ramp: the dark scheme's brand[800]/[600]
              // are LIGHT mint, which would make the white copy unreadable.
              colors: [
                CareColors.brandFixed(800),
                CareColors.brandFixed(600),
              ],
            ),
          ),
          child: Stack(
            children: [
              // Warm marigold glow, top-right.
              Positioned(
                right: -48,
                top: -36,
                child: _glow(CareColors.accentFixed(400), 180, 0.20),
              ),
              // Cool brand glow, bottom-left, for depth.
              Positioned(
                left: -56,
                bottom: -60,
                child: _glow(CareColors.brandFixed(300), 200, 0.22),
              ),
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      Space.lg, Space.md, Space.lg, bottomRadius + Space.sm),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _glow(Color color, double size, double opacity) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: opacity), color.withValues(alpha: 0)],
          ),
        ),
      );
}

/// A circular avatar showing a photo, else colourful initials on a theme tint.
///
/// Every avatar in the app goes through this widget, so a missing, broken or
/// loading photo always falls back to initials instead of a blank circle.
class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.size = 48,
    this.height,
    this.radius,
    this.onDark = false,
    this.colorful = false,
    this.initialsVariant = TypeVariant.body,
  });
  final String name;
  final String? photoUrl;
  final double size;

  /// Only for non-square avatars (e.g. a tall profile card). Defaults to [size].
  final double? height;

  /// Card-style clip; null keeps the classic circular avatar.
  final BorderRadius? radius;
  final bool onDark;

  /// Deterministic per-name tint, used by directory lists to read lively.
  final bool colorful;
  final TypeVariant initialsVariant;

  @override
  Widget build(BuildContext context) {
    final h = height ?? size;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0])
        .join()
        .toUpperCase();

    Widget clip(Widget child) => radius != null
        ? ClipRRect(borderRadius: radius!, child: child)
        : ClipOval(child: child);

    final url = photoUrl?.trim();
    if (url != null && url.isNotEmpty) {
      return clip(Image.network(
        url,
        width: size,
        height: h,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _initials(context, initials, h),
        // Show initials while the bytes load so a slow network never leaves a
        // blank circle. Once loaded, the real photo replaces them.
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return _initials(context, initials, h);
        },
      ));
    }
    return _initials(context, initials, h);
  }

  Widget _initials(BuildContext context, String initials, double h) {
    final c = context.care;
    final Color bg;
    final Color fg;
    if (colorful) {
      final palettes = <(Color, Color)>[
        (c.brand(100), c.brand(700)),
        (c.accent(100), c.accent(700)),
        (c.feedback('info50'), c.feedback('info600')),
        (c.feedback('success50'), c.feedback('success600')),
        (c.brand(50), c.brand(800)),
      ];
      final p = palettes[name.hashCode.abs() % palettes.length];
      bg = p.$1;
      fg = p.$2;
    } else if (onDark) {
      bg = Colors.white.withValues(alpha: 0.18);
      fg = Colors.white;
    } else {
      bg = c.brand(100);
      fg = c.brand(700);
    }
    final border = onDark
        ? Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5)
        : null;
    final decoration = radius == null
        ? BoxDecoration(color: bg, shape: BoxShape.circle, border: border)
        : BoxDecoration(color: bg, borderRadius: radius, border: border);
    return Container(
      width: size,
      height: h,
      decoration: decoration,
      alignment: Alignment.center,
      child: AppText(initials.isEmpty ? '•' : initials,
          variant: initialsVariant,
          weight: AppFontWeight.extrabold,
          color: fg),
    );
  }
}

/// A compact premium stat card: a coloured icon chip, a big value and a label,
/// with soft depth. [filled] paints a vibrant gradient (white text) for the
/// hero metric; otherwise a clean surface card tinted by [tint].
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.tint,
    this.filled = false,
    this.onTap,
  });

  final IconData icon;
  final String value;
  final String label;

  /// Base colour for the icon chip / gradient (defaults to brand).
  final Color? tint;
  final bool filled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    // A filled tile always uses white text, so its base must stay a deep teal
    // in dark mode too (the dark brand ramp is light mint).
    final base = tint ?? (c.isDark ? CareColors.brandFixed(600) : c.brand(600));
    final body = Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        gradient: filled
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [base, Color.lerp(base, Colors.black, 0.18)!],
              )
            : null,
        color: filled ? null : c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: filled ? null : Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: filled
                ? base.withValues(alpha: 0.35)
                : c.shadow.withValues(alpha: c.isDark ? 0.5 : 0.08),
            blurRadius: filled ? 18 : 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: filled
                  ? Colors.white.withValues(alpha: 0.22)
                  : base.withValues(alpha: c.isDark ? 0.24 : 0.12),
              borderRadius: BorderRadius.circular(Radii.sm + 2),
            ),
            child: Icon(icon,
                size: 18, color: filled ? Colors.white : base),
          ),
          const SizedBox(height: Space.sm + 2),
          AppText(value,
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              numeric: true,
              maxLines: 1,
              color: filled ? Colors.white : c.text),
          const SizedBox(height: 1),
          AppText(label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.semibold,
              maxLines: 1,
              color: filled
                  ? Colors.white.withValues(alpha: 0.85)
                  : c.textMuted),
        ],
      ),
    );
    if (onTap == null) return body;
    return _Press(onTap: onTap!, child: body);
  }
}

/// A clean elevated surface card with generous radius + soft depth, the base
/// for premium content blocks.
class PremiumCard extends StatelessWidget {
  const PremiumCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.lg),
    this.onTap,
    this.gradient,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null ? c.surface : null,
        borderRadius: BorderRadius.circular(Radii.card),
        border: gradient == null ? Border.all(color: c.border) : null,
        // A bordered surface already separates itself; stacking a drop shadow
        // on top of the hairline reads as a grey halo in lists. Only the
        // borderless (filled) variant gets a soft lift.
        boxShadow: gradient == null
            ? null
            : [
                BoxShadow(
                  color: c.shadow.withValues(alpha: c.isDark ? 0.4 : 0.10),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: child,
    );
    if (onTap == null) return body;
    return _Press(onTap: onTap!, child: body);
  }
}

/// A fade + slide-up entrance, GPU-only (opacity + transform). Give each item
/// in a list an increasing [delay] for a staggered reveal.
class Entrance extends StatefulWidget {
  const Entrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 16,
  });
  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (_, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(
          offset: Offset(0, widget.offset * (1 - _curve.value)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

/// Small internal press-scale (kept here so premium widgets are self-contained).
class _Press extends StatefulWidget {
  const _Press({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.98 : 1,
        duration: const Duration(milliseconds: 110),
        child: widget.child,
      ),
    );
  }
}
