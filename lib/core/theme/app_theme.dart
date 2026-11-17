import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'care_colors.dart';
import 'spacing.dart';
import 'typography.dart';

/// Dark status-bar icons (battery/time) for light screens.
const SystemUiOverlayStyle kDarkStatusBar = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark, // Android
  statusBarBrightness: Brightness.light, // iOS
);

/// Light status-bar icons for the teal brand banner.
const SystemUiOverlayStyle kLightStatusBar = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
);

/// Builds [ThemeData] for light and dark schemes, each carrying a [CareColors]
/// extension, the Plus Jakarta text theme, and component defaults tuned to the
/// RN look.
class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(CareColors.light());
  static ThemeData dark() => _build(CareColors.dark());

  static ThemeData _build(CareColors c) {
    final scheme = ColorScheme(
      brightness: c.brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primarySoft,
      onPrimaryContainer: c.primaryText,
      secondary: c.live,
      onSecondary: c.brand(950),
      secondaryContainer: c.liveSoft,
      onSecondaryContainer: c.brand(950),
      error: c.danger,
      onError: c.headerBadgeText,
      errorContainer: c.dangerSoft,
      onErrorContainer: c.danger,
      surface: c.surface,
      onSurface: c.text,
      surfaceTint: c.surface,
      onSurfaceVariant: c.textMuted,
      outline: c.borderStrong,
      outlineVariant: c.border,
      inverseSurface: c.text,
      onInverseSurface: c.surface,
      inversePrimary: c.primaryText,
      shadow: c.shadow,
      scrim: c.scrim,
    );

    final text = _textTheme(c.text);

    return ThemeData(
      useMaterial3: true,
      brightness: c.brightness,
      fontFamily: kFontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.bg,
      dividerColor: c.border,
      textTheme: text,
      iconTheme: IconThemeData(color: c.text),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.primary,
        selectionColor: c.primarySoft,
        selectionHandleColor: c.primary,
      ),
      extensions: [c],
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: c.surface,
        foregroundColor: c.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        systemOverlayStyle: c.isDark ? kLightStatusBar : kDarkStatusBar,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: c.border),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          minimumSize: const Size(0, kButtonHeight),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          textStyle: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.primaryText,
          minimumSize: const Size(0, kButtonHeight),
          side: BorderSide(color: c.borderStrong),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceMuted,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          borderSide: BorderSide(color: c.focus, width: 2),
        ),
        hintStyle: text.bodyMedium?.copyWith(color: c.textMuted),
      ),
    );
  }

  static TextTheme _textTheme(Color color) {
    TextStyle s(TypeVariant v, FontWeight w) {
      final t = TypeScale.of(v);
      return TextStyle(
        fontFamily: kFontFamily,
        fontSize: t.size,
        height: t.line / t.size,
        fontWeight: w,
        color: color,
      );
    }

    return TextTheme(
      displayLarge: s(TypeVariant.display, FontWeight.w800),
      headlineLarge: s(TypeVariant.h1, FontWeight.w700),
      headlineMedium: s(TypeVariant.h2, FontWeight.w700),
      titleLarge: s(TypeVariant.title, FontWeight.w600),
      titleMedium: s(TypeVariant.lead, FontWeight.w600),
      bodyLarge: s(TypeVariant.body, FontWeight.w400),
      bodyMedium: s(TypeVariant.body, FontWeight.w400),
      bodySmall: s(TypeVariant.small, FontWeight.w400),
      labelSmall: s(TypeVariant.caption, FontWeight.w500),
    );
  }
}

/// Convenience: `context.care` → the active [CareColors].
extension CareColorsContext on BuildContext {
  CareColors get care => Theme.of(this).extension<CareColors>()!;
}
