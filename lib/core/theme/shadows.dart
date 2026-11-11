import 'package:flutter/painting.dart';

/// Elevation shadows ported from `carenative/src/theme/index.ts`.
///
/// RN used iOS shadow params + Android elevation; in Flutter both render as
/// [BoxShadow]s. Dark mode shadows are pure black; light mode uses the ink-900
/// green-tinted near-black.
class Shadows {
  const Shadows._();

  static const Color _lightBase = Color(0xFF141A18); // ink 900
  static const Color _darkBase = Color(0xFF000000);

  /// Resting card elevation (subtle).
  static List<BoxShadow> card({required bool dark}) => [
        BoxShadow(
          color: (dark ? _darkBase : _lightBase).withValues(alpha: 0.06),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ];

  /// Popover / sheet elevation (pronounced).
  static List<BoxShadow> pop({required bool dark}) => [
        BoxShadow(
          color: (dark ? _darkBase : _lightBase).withValues(alpha: 0.18),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ];
}
