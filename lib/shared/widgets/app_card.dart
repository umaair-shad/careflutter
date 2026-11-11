import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/shadows.dart';
import '../../core/theme/spacing.dart';
import '../motion/press_scale.dart';

/// Surface card, ported from RN `Card` in `ui.tsx`.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padded = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final box = Container(
      padding: padded ? const EdgeInsets.all(Space.lg) : null,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
        boxShadow: Shadows.card(dark: c.isDark),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return PressScale(onTap: onTap, scale: 0.99, child: box);
  }
}
