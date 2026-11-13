import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/i18n/settings_controller.dart';
import '../../core/theme/app_theme.dart';
import '../motion/press_scale.dart';

/// Light/dark switch for the app headers. Flipping it writes an explicit
/// preference (never back to `system`), so the choice sticks.
class ThemeToggle extends ConsumerWidget {
  const ThemeToggle({super.key, this.size = 23});
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PressScale(
      onTap: () => ref
          .read(settingsProvider.notifier)
          .setThemePref(dark ? ThemePref.light : ThemePref.dark),
      child: Icon(dark ? LucideIcons.sun : LucideIcons.moon,
          size: size, color: c.text),
    );
  }
}
