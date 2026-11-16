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

/// Corner radii. Inputs/chips are tighter than cards; sheets/heroes are roundest.
class Radii {
  const Radii._();
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

/// Minimum touch target (Android 48dp; also clears iOS 44pt).
const double kTouch = 48;

/// One height for every button in the app (meets 48dp minimum touch target).
const double kButtonHeight = 48;
