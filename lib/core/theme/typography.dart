/// Type scale ported from `carenative/src/theme/index.ts`.
///
/// Ratio ~1.2 so steps read as distinct on small screens. A global text-scale
/// multiplier (small/medium/large) is applied by the text widget, not here.

enum TypeVariant { caption, small, body, lead, title, h2, h1, display }

/// Font family name declared in `pubspec.yaml`.
const String kFontFamily = 'PlusJakartaSans';

class TypeScale {
  const TypeScale._();

  static const Map<TypeVariant, ({double size, double line})> _scale = {
    TypeVariant.caption: (size: 12, line: 16),
    TypeVariant.small: (size: 14, line: 20),
    TypeVariant.body: (size: 16, line: 24),
    TypeVariant.lead: (size: 18, line: 26),
    TypeVariant.title: (size: 20, line: 28),
    TypeVariant.h2: (size: 24, line: 32),
    TypeVariant.h1: (size: 30, line: 38),
    TypeVariant.display: (size: 36, line: 42),
  };

  static ({double size, double line}) of(TypeVariant v) => _scale[v]!;
}

/// Font weight tokens (Plus Jakarta Sans), as declared in `pubspec.yaml`.
enum AppFontWeight { regular, medium, semibold, bold, extrabold }
