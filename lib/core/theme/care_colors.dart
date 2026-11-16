import 'package:flutter/material.dart';

/// CareSaath color system ported 1:1 from `carenative/src/theme/colors.ts`.
///
/// Brand: deep "care" teal. Accent: marigold, used sparingly for live moments.
/// Ink: green-tinted neutrals. Every scale has a light and dark palette with the
/// same keys; semantic roles mirror the RN `semantic()` mapping. Exposed as a
/// [ThemeExtension] so widgets read `Theme.of(context).extension<CareColors>()`.
@immutable
class CareColors extends ThemeExtension<CareColors> {
  const CareColors({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textMuted,
    required this.textSubtle,
    required this.primary,
    required this.primaryPressed,
    required this.primarySoft,
    required this.primaryText,
    required this.onPrimary,
    required this.live,
    required this.liveSoft,
    required this.danger,
    required this.dangerSoft,
    required this.focus,
    required this.ring,
    required this.shadow,
    required this.scrim,
    required this.ripple,
  });

  final Brightness brightness;

  // Semantic roles (mirror RN `semantic()`).
  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textMuted;
  final Color textSubtle;
  final Color primary;
  final Color primaryPressed;
  final Color primarySoft;
  final Color primaryText;
  final Color onPrimary;
  final Color live;
  final Color liveSoft;
  final Color danger;
  final Color dangerSoft;
  final Color focus;
  final Color ring;
  final Color shadow;
  final Color scrim;
  final Color ripple;

  bool get isDark => brightness == Brightness.dark;

  /// Raw scale accessor for the active scheme.
  Color brand(int shade) =>
      (isDark ? _darkBrand : _lightBrand)[shade] ?? (throw _badShade('brand', shade));
  Color accent(int shade) =>
      (isDark ? _darkAccent : _lightAccent)[shade] ?? (throw _badShade('accent', shade));
  Color ink(int shade) =>
      (isDark ? _darkInk : _lightInk)[shade] ?? (throw _badShade('ink', shade));
  Color feedback(String key) =>
      (isDark ? _darkFeedback : _lightFeedback)[key] ??
      (throw ArgumentError('No feedback color "$key"'));

  /// The light brand/accent/ink scales in both schemes, for brand chrome that is
  /// teal on purpose (headers, hero cards, the logo).
  static Color brandFixed(int shade) => _lightBrand[shade]!;
  static Color accentFixed(int shade) => _lightAccent[shade]!;
  static Color inkFixed(int shade) => _lightInk[shade]!;

  static ArgumentError _badShade(String scale, int shade) =>
      ArgumentError('No $scale shade $shade');

  factory CareColors.light() => _build(
        Brightness.light,
        _lightBrand,
        _lightAccent,
        _lightInk,
        _lightFeedback,
      );

  factory CareColors.dark() => _build(
        Brightness.dark,
        _darkBrand,
        _darkAccent,
        _darkInk,
        _darkFeedback,
      );

  static CareColors _build(
    Brightness b,
    Map<int, Color> brand,
    Map<int, Color> accent,
    Map<int, Color> ink,
    Map<String, Color> feedback,
  ) {
    final dark = b == Brightness.dark;
    return CareColors(
      brightness: b,
      bg: ink[25]!,
      surface: ink[0]!,
      surfaceMuted: ink[50]!,
      border: ink[100]!,
      borderStrong: ink[200]!,
      text: ink[900]!,
      textMuted: ink[500]!,
      textSubtle: ink[500]!,
      primary: dark ? const Color(0xFF1B8074) : brand[700]!,
      primaryPressed: dark ? const Color(0xFF167267) : brand[800]!,
      primarySoft: brand[50]!,
      primaryText: dark ? brand[700]! : brand[700]!,
      onPrimary: const Color(0xFFFFFFFF),
      live: accent[400]!,
      liveSoft: accent[50]!,
      danger: feedback['danger600']!,
      dangerSoft: feedback['danger50']!,
      focus: dark ? brand[600]! : brand[500]!,
      ring: ink[0]!,
      shadow: dark ? const Color(0xFF000000) : const Color(0xFF141A18),
      scrim: dark ? const Color(0x99000000) : const Color(0x73072522),
      ripple: dark ? const Color(0x1AFFFFFF) : const Color(0x1F135C54),
    );
  }

  @override
  CareColors copyWith({
    Brightness? brightness,
    Color? bg,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? borderStrong,
    Color? text,
    Color? textMuted,
    Color? textSubtle,
    Color? primary,
    Color? primaryPressed,
    Color? primarySoft,
    Color? primaryText,
    Color? onPrimary,
    Color? live,
    Color? liveSoft,
    Color? danger,
    Color? dangerSoft,
    Color? focus,
    Color? ring,
    Color? shadow,
    Color? scrim,
    Color? ripple,
  }) {
    return CareColors(
      brightness: brightness ?? this.brightness,
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      textSubtle: textSubtle ?? this.textSubtle,
      primary: primary ?? this.primary,
      primaryPressed: primaryPressed ?? this.primaryPressed,
      primarySoft: primarySoft ?? this.primarySoft,
      primaryText: primaryText ?? this.primaryText,
      onPrimary: onPrimary ?? this.onPrimary,
      live: live ?? this.live,
      liveSoft: liveSoft ?? this.liveSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      focus: focus ?? this.focus,
      ring: ring ?? this.ring,
      shadow: shadow ?? this.shadow,
      scrim: scrim ?? this.scrim,
      ripple: ripple ?? this.ripple,
    );
  }

  @override
  CareColors lerp(ThemeExtension<CareColors>? other, double t) {
    if (other is! CareColors) return this;
    // Schemes swap wholesale (no per-scheme remount in Flutter); snap at the
    // midpoint rather than blending two palettes into muddy intermediates.
    return t < 0.5 ? this : other;
  }

  // ---- Palettes (verbatim from colors.ts) ----------------------------------

  static const Map<int, Color> _lightBrand = {
    50: Color(0xFFEDF8F6),
    100: Color(0xFFD3EFEA),
    200: Color(0xFFA8DED5),
    300: Color(0xFF73C6B9),
    400: Color(0xFF43A89A),
    500: Color(0xFF238C7F),
    600: Color(0xFF167267),
    700: Color(0xFF135C54),
    800: Color(0xFF134A45),
    900: Color(0xFF123E3A),
    950: Color(0xFF072522),
  };
  static const Map<int, Color> _lightAccent = {
    50: Color(0xFFFFF8EB),
    100: Color(0xFFFDEBC6),
    200: Color(0xFFFBD88D),
    400: Color(0xFFF5B544),
    500: Color(0xFFEE9B1D),
    600: Color(0xFFD27A12),
    700: Color(0xFFAE5913),
  };
  static const Map<int, Color> _lightInk = {
    0: Color(0xFFFFFFFF),
    25: Color(0xFFF7F9F8),
    50: Color(0xFFF0F4F3),
    100: Color(0xFFE4EAE8),
    200: Color(0xFFD2DAD8),
    300: Color(0xFFB2BDBA),
    400: Color(0xFF85918E),
    500: Color(0xFF63706C),
    600: Color(0xFF4B5754),
    700: Color(0xFF38423F),
    800: Color(0xFF242C2A),
    900: Color(0xFF141A18),
  };
  static const Map<String, Color> _lightFeedback = {
    'success50': Color(0xFFECFDF3),
    'success200': Color(0xFFBBF7D0),
    'success600': Color(0xFF15803D),
    'success700': Color(0xFF166534),
    'warning50': Color(0xFFFFFBEB),
    'warning200': Color(0xFFFDE68A),
    'warning600': Color(0xFFB45309),
    'warning700': Color(0xFF92400E),
    'danger50': Color(0xFFFEF2F2),
    'danger100': Color(0xFFFEE2E2),
    'danger200': Color(0xFFFECACA),
    'danger300': Color(0xFFFCA5A5),
    'danger500': Color(0xFFEF4444),
    'danger600': Color(0xFFDC2626),
    'danger700': Color(0xFFB91C1C),
    'info50': Color(0xFFEFF6FF),
    'info200': Color(0xFFBFDBFE),
    'info600': Color(0xFF2563EB),
    'info700': Color(0xFF1D4ED8),
  };

  static const Map<int, Color> _darkBrand = {
    50: Color(0xFF10302C),
    100: Color(0xFF163D38),
    200: Color(0xFF1F544D),
    300: Color(0xFF2B6B63),
    400: Color(0xFF38857B),
    500: Color(0xFF43A89A),
    600: Color(0xFF5CC0B2),
    700: Color(0xFF73C6B9),
    800: Color(0xFF93D9CD),
    900: Color(0xFFA8DED5),
    950: Color(0xFF062320),
  };
  static const Map<int, Color> _darkAccent = {
    50: Color(0xFF2C2210),
    100: Color(0xFF3B2D12),
    200: Color(0xFF6E5220),
    400: Color(0xFFF5B544),
    500: Color(0xFFF0A530),
    600: Color(0xFFF2AC3D),
    700: Color(0xFFF7C56B),
  };
  static const Map<int, Color> _darkInk = {
    0: Color(0xFF161E1C),
    25: Color(0xFF0D1312),
    50: Color(0xFF1D2624),
    100: Color(0xFF28322F),
    200: Color(0xFF354240),
    300: Color(0xFF4B5956),
    400: Color(0xFF808D89),
    500: Color(0xFF9BA7A3),
    600: Color(0xFFB4BEBA),
    700: Color(0xFFCAD2CF),
    800: Color(0xFFDFE5E3),
    900: Color(0xFFEEF2F1),
  };
  static const Map<String, Color> _darkFeedback = {
    'success50': Color(0xFF0F2A1C),
    'success200': Color(0xFF1D5A36),
    'success600': Color(0xFF1F9A4F),
    'success700': Color(0xFF5AD68A),
    'warning50': Color(0xFF2B220E),
    'warning200': Color(0xFF6A4F12),
    'warning600': Color(0xFFE0A33A),
    'warning700': Color(0xFFF3C46A),
    'danger50': Color(0xFF2E1616),
    'danger100': Color(0xFF3A1A1A),
    'danger200': Color(0xFF6B2626),
    'danger300': Color(0xFF8F3434),
    'danger500': Color(0xFFF26B6B),
    'danger600': Color(0xFFE5484D),
    'danger700': Color(0xFFFF8A8A),
    'info50': Color(0xFF121F36),
    'info200': Color(0xFF25407A),
    'info600': Color(0xFF6B9BFF),
    'info700': Color(0xFF9DBCFF),
  };
}
