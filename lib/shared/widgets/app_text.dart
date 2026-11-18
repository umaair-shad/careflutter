import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n/settings_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/typography.dart';

/// Flutter weights for the Plus Jakarta (Latin) faces.
const Map<AppFontWeight, FontWeight> _latinWeight = {
  AppFontWeight.regular: FontWeight.w400,
  AppFontWeight.medium: FontWeight.w500,
  AppFontWeight.semibold: FontWeight.w600,
  AppFontWeight.bold: FontWeight.w700,
  AppFontWeight.extrabold: FontWeight.w800,
};

/// Urdu uses the system font one step lighter (Arabic script reads heavier).
const Map<AppFontWeight, FontWeight> _systemWeight = {
  AppFontWeight.regular: FontWeight.w400,
  AppFontWeight.medium: FontWeight.w400,
  AppFontWeight.semibold: FontWeight.w500,
  AppFontWeight.bold: FontWeight.w600,
  AppFontWeight.extrabold: FontWeight.w700,
};

/// Text primitive ported from RN `Text.tsx`: variant/weight/color/align, a
/// global text-scale multiplier, Urdu system-font metrics, and a `numeric` mode
/// (Latin face, forced LTR) for digits, codes and money.
class AppText extends ConsumerWidget {
  const AppText(
    this.data, {
    super.key,
    this.variant = TypeVariant.body,
    this.weight = AppFontWeight.regular,
    this.color,
    this.align,
    this.maxLines,
    this.overflow,
    this.tabular = false,
    this.numeric = false,
    this.textDirection,
  });

  final String data;
  final TypeVariant variant;
  final AppFontWeight weight;
  final Color? color;
  final TextAlign? align;
  final int? maxLines;

  /// Explicit overflow. Defaults to null so long text wraps instead of being
  /// cut with "..."; callers that truly need a single-line ellipsis (compact
  /// metric rows, nav labels) opt in explicitly.
  final TextOverflow? overflow;
  final bool tabular;
  final bool numeric;

  /// Optional hard override. When omitted, direction follows the CONTENT:
  /// Arabic/Urdu script renders RTL, everything else (English, numbers, codes,
  /// medicine names) stays LTR even while the app UI is in Urdu. This stops
  /// clinical text and chat messages from being mirrored.
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final scale = s.textScale;
    final spec = TypeScale.of(variant);
    final c = color ?? context.care.text;

    final features = tabular ? const [FontFeature.tabularFigures()] : null;

    // Direction follows the text itself, not the surrounding UI locale. An
    // English sentence, a date, a medicine name or a phone number inside the
    // Urdu UI must read left-to-right; only Urdu/Arabic script reads RTL.
    final hasRtl = _rtlLetter.hasMatch(data);
    final dir = textDirection ?? (hasRtl ? TextDirection.rtl : TextDirection.ltr);
    final isNumericLike = numeric || (_digit.hasMatch(data) && !hasRtl);

    if (!hasRtl || !s.isRTL) {
      // Latin (Plus Jakarta) metrics for English content and numbers.
      final size = (spec.size * scale);
      final style = TextStyle(
        fontFamily: kFontFamily,
        fontSize: size,
        height: spec.line / spec.size,
        fontWeight: _latinWeight[weight],
        color: c,
        fontFeatures: features,
      );
      return Text(
        data,
        style: style,
        textAlign: align ?? (isNumericLike ? TextAlign.start : null),
        maxLines: maxLines,
        overflow: overflow,
        textDirection: dir,
      );
    }

    // Urdu: system font, a touch larger, 1.6x line height, no letter-spacing.
    final size = (spec.size * scale * 1.05);
    final style = TextStyle(
      fontSize: size,
      height: 1.6,
      fontWeight: _systemWeight[weight],
      color: c,
      fontFeatures: features,
    );
    return Text(
      data,
      style: style,
      textAlign: align,
      maxLines: maxLines,
      overflow: overflow,
      textDirection: dir,
    );
  }
}

/// Any decimal digit, and any Arabic-script letter (Urdu included).
final _digit = RegExp(r'[0-9]');
final _rtlLetter = RegExp(r'[؀-ۿݐ-ݿ]');
