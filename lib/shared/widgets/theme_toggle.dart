import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/i18n/settings_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/typography.dart';
import '../../core/theme/spacing.dart';
import '../motion/press_scale.dart';

/// One visual language for every home-header action (theme, language, bell).
///
/// Uses the header-specific tokens so the controls stay crisp on the mint
/// header in light mode AND on the deep-teal header in dark mode — reading
/// `surface`/`text` here is what made the old controls look dull.
class HeaderControl extends StatelessWidget {
  const HeaderControl({
    super.key,
    required this.onTap,
    required this.child,
    this.tooltip,
    this.semanticLabel,
    this.width = 40,
    this.height = 40,
  });

  final VoidCallback onTap;
  final Widget child;
  final String? tooltip;
  final String? semanticLabel;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final button = PressScale(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: semanticLabel ?? tooltip,
        child: Container(
          width: width,
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.headerControl,
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(color: c.headerControlBorder),
          ),
          child: child,
        ),
      ),
    );
    if (tooltip == null || tooltip!.isEmpty) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// Light/dark switch for the app headers. Flipping it writes an explicit
/// preference (never back to `system`), so the choice sticks.
class ThemeToggle extends ConsumerWidget {
  const ThemeToggle({super.key, this.size = 19, this.tooltip});

  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return HeaderControl(
      tooltip: tooltip,
      semanticLabel: tooltip ?? (dark ? 'Switch to light mode' : 'Switch to dark mode'),
      onTap: () => ref
          .read(settingsProvider.notifier)
          .setThemePref(dark ? ThemePref.light : ThemePref.dark),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOut,
        child: Icon(
          dark ? LucideIcons.sun : LucideIcons.moon,
          key: ValueKey(dark),
          size: size,
          color: c.headerOn,
        ),
      ),
    );
  }
}

/// English ⇄ اردو switch for the app headers. Shows the language you would
/// switch TO (the target), matching the welcome screen's toggle.
class LangToggle extends ConsumerWidget {
  const LangToggle({super.key, this.tooltip});

  final String? tooltip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    final toUrdu = locale == AppLocale.en;
    return HeaderControl(
      tooltip: tooltip,
      semanticLabel: tooltip ?? (toUrdu ? 'Switch to Urdu' : 'Switch to English'),
      onTap: () => ref
          .read(settingsProvider.notifier)
          .setLocale(toUrdu ? AppLocale.ur : AppLocale.en),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          toUrdu ? 'اردو' : 'EN',
          textDirection: toUrdu ? TextDirection.rtl : TextDirection.ltr,
          style: TextStyle(
            fontFamily: kFontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: c.headerOn,
          ),
        ),
      ),
    );
  }
}
