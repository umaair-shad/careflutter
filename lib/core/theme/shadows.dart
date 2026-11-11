import 'package:flutter/painting.dart';

/// Soft, diffused elevation shadows — a premium, understated feel (layered low-
/// opacity shadows rather than one aggressive drop-shadow). Ported in spirit
/// from `carenative/src/theme/index.ts`; colors unchanged (ink-900 / black).
class Shadows {
  const Shadows._();

  static const Color _lightBase = Color(0xFF141A18); // ink 900
  static const Color _darkBase = Color(0xFF000000);

  /// Resting card elevation — barely-there, two soft layers.
  static List<BoxShadow> card({required bool dark}) {
    final b = dark ? _darkBase : _lightBase;
    return [
      BoxShadow(
          color: b.withValues(alpha: dark ? 0.22 : 0.04),
          blurRadius: 10,
          offset: const Offset(0, 2)),
      BoxShadow(
          color: b.withValues(alpha: dark ? 0.14 : 0.02),
          blurRadius: 2,
          offset: const Offset(0, 1)),
    ];
  }

  /// Floating surface (search card, role cards, sheets) — a wide, gentle wash.
  static List<BoxShadow> pop({required bool dark}) {
    final b = dark ? _darkBase : _lightBase;
    return [
      BoxShadow(
          color: b.withValues(alpha: dark ? 0.40 : 0.07),
          blurRadius: 28,
          spreadRadius: -4,
          offset: const Offset(0, 12)),
      BoxShadow(
          color: b.withValues(alpha: dark ? 0.24 : 0.04),
          blurRadius: 8,
          spreadRadius: -2,
          offset: const Offset(0, 3)),
    ];
  }
}
