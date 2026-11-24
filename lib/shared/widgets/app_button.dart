import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/i18n/settings_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/care_colors.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import '../motion/press_scale.dart';
import 'app_text.dart';

enum ButtonVariant { primary, secondary, ghost, danger, dangerOutline, success, live }

class _VariantStyle {
  const _VariantStyle(this.bg, this.fg, {this.border, this.gradientTop, this.glow});
  final Color bg;
  final Color fg;
  final Color? border;

  /// Lighter top stop for a subtle vertical gradient on filled buttons.
  final Color? gradientTop;

  /// Soft colored shadow under filled buttons.
  final Color? glow;
}

/// Primary action button, ported from RN `Button` in `ui.tsx`. One height for
/// every button; width follows the layout (`block` stretches).
class AppButton extends ConsumerWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = ButtonVariant.primary,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.block = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final ButtonVariant variant;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool loading;
  final bool block;

  static const bgKey = Key('app_button_bg');

  _VariantStyle _style(CareColors c) {
    switch (variant) {
      case ButtonVariant.primary:
        return _VariantStyle(c.primary, c.onPrimary,
            gradientTop: c.isDark ? const Color(0xFF229587) : c.brand(600), glow: c.primary);
      case ButtonVariant.secondary:
        return _VariantStyle(c.surface, c.text, border: c.borderStrong);
      case ButtonVariant.ghost:
        return _VariantStyle(Colors.transparent, c.primaryText);
      case ButtonVariant.danger:
        return _VariantStyle(c.danger, const Color(0xFFFFFFFF),
            gradientTop: c.feedback('danger500'), glow: c.danger);
      case ButtonVariant.dangerOutline:
        return _VariantStyle(c.dangerSoft, c.feedback('danger700'),
            border: c.feedback('danger200'));
      case ButtonVariant.success:
        return _VariantStyle(c.feedback('success600'), const Color(0xFFFFFFFF),
            gradientTop: c.feedback('success600'), glow: c.feedback('success600'));
      case ButtonVariant.live:
        return _VariantStyle(c.live, c.brand(950),
            gradientTop: c.accent(400), glow: c.accent(400));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final largeText = ref.watch(settingsProvider.select((s) => s.largeText));
    final v = _style(c);
    final disabled = onPressed == null || loading;
    final height = kButtonHeight + (largeText ? 8 : 0);

    final isArrow = icon == LucideIcons.arrowRight ||
        icon == LucideIcons.arrowUpRight ||
        icon == LucideIcons.chevronRight;
    final effectiveLeading =
        trailingIcon != null ? icon : (isArrow ? null : icon);
    final effectiveTrailing = trailingIcon ?? (isArrow ? icon : null);

    // Every button is exactly one row tall. Labels stay short by design; a
    // stray long string is ellipsised instead of stretching the button.
    final content = loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: v.fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (effectiveLeading != null) ...[
                Icon(effectiveLeading, size: 18, color: v.fg),
                const SizedBox(width: Space.sm),
              ],
              Flexible(
                child: AppText(
                  label,
                  variant: TypeVariant.body,
                  weight: AppFontWeight.bold,
                  color: v.fg,
                  align: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (effectiveTrailing != null) ...[
                const SizedBox(width: Space.sm),
                Icon(effectiveTrailing, size: 18, color: v.fg),
              ],
            ],
          );

    final box = Container(
      key: bgKey,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      decoration: BoxDecoration(
        color: v.bg,
        borderRadius: BorderRadius.circular(Radii.md),
        border: v.border != null ? Border.all(color: v.border!) : null,
      ),
      alignment: Alignment.center,
      child: content,
    );

    final opacity = Opacity(opacity: disabled ? 0.5 : 1.0, child: box);

    return PressScale(
      onTap: disabled ? null : onPressed,
      child: block ? SizedBox(width: double.infinity, child: opacity) : opacity,
    );
  }
}
