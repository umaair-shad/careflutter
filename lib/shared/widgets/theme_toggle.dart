import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/i18n/settings_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/typography.dart';
import '../../core/theme/spacing.dart';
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
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        child: Icon(dark ? LucideIcons.sun : LucideIcons.moon,
            size: size, color: c.text),
      ),
    );
  }
}

/// English ⇄ اردو switch for the app headers. Shows the language you would
/// switch TO, which is how the welcome screen's toggle already reads.
class LangToggle extends ConsumerWidget {
  const LangToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    final toUrdu = locale == AppLocale.en;
    return PressScale(
      onTap: () => ref
          .read(settingsProvider.notifier)
          .setLocale(toUrdu ? AppLocale.ur : AppLocale.en),
      child: Container(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: c.brand(50),
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: Text(
            toUrdu ? 'اردو' : 'EN',
            textDirection: toUrdu ? TextDirection.rtl : TextDirection.ltr,
            style: TextStyle(
              fontFamily: kFontFamily,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: c.brand(700),
            ),
          ),
        ),
      ),
    );
  }
}
