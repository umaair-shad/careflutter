// Design tokens ported from `carenative/src/theme/index.ts`.

/// 4-pt spacing scale.
class Space {
  const Space._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

/// Corner radii. One token per surface type so every screen looks like it
/// belongs to the same app: chips/buttons/inputs use [md], every content card
/// uses [card], and only bottom sheets stay round at [xl].
class Radii {
  const Radii._();
  static const double sm = 8;
  static const double md = 12;

  /// The single card radius. Slightly tighter than a pill, calm and
  /// professional — replaces the old 18/20/24px one-off card radii.
  static const double card = 16;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

/// Minimum touch target (Android 48dp; also clears iOS 44pt).
const double kTouch = 48;

/// One height for every button in the app (meets 48dp minimum touch target).
const double kButtonHeight = 48;
