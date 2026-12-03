import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App settings, ported from `carenative/src/i18n/index.tsx` (SettingsProvider).

enum AppLocale { en, ur }

enum TextSize { small, medium, large }

/// 'system' follows the platform's dark-mode setting.
enum ThemePref { system, light, dark }

/// Multiplier applied to every type size (SRS §7.1: large-text option).
const Map<TextSize, double> kTextScale = {
  TextSize.small: 0.9,
  TextSize.medium: 1.0,
  TextSize.large: 1.2,
};

const _langKey = 'caresaath.settings.lang';
const _sizeKey = 'caresaath.settings.textSize';
const _themeKey = 'caresaath.settings.theme';

@immutable
class Settings {
  const Settings({
    required this.locale,
    required this.textSize,
    required this.themePref,
    required this.scheme,
    required this.reduceMotion,
  });

  final AppLocale locale;
  final TextSize textSize;
  final ThemePref themePref;

  /// The scheme in effect now (themePref resolved against the platform).
  final Brightness scheme;
  final bool reduceMotion;

  bool get isRTL => locale == AppLocale.ur;
  double get textScale => kTextScale[textSize]!;
  bool get largeText => textSize == TextSize.large;
  Locale get materialLocale => Locale(locale.name);
}

/// Provides the preloaded [SharedPreferences] (override in `main` and tests).
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('override sharedPreferencesProvider'),
);

/// Current platform brightness (the app keeps this in sync with MediaQuery).
final platformBrightnessProvider =
    Provider<Brightness>((ref) => Brightness.light);

/// Whether the platform asked to reduce motion (MediaQuery.disableAnimations).
final reduceMotionProvider = Provider<bool>((ref) => false);

class SettingsController extends Notifier<Settings> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  Settings build() {
    final platform = ref.watch(platformBrightnessProvider);
    final reduce = ref.watch(reduceMotionProvider);
    return _compute(platform: platform, reduceMotion: reduce);
  }

  Settings _compute({required Brightness platform, required bool reduceMotion}) {
    final locale = _prefs.getString(_langKey) == 'ur' ? AppLocale.ur : AppLocale.en;
    final size = switch (_prefs.getString(_sizeKey)) {
      'small' => TextSize.small,
      'large' => TextSize.large,
      _ => TextSize.medium,
    };
    final pref = switch (_prefs.getString(_themeKey)) {
      'light' => ThemePref.light,
      'dark' => ThemePref.dark,
      _ => ThemePref.system,
    };
    final scheme = switch (pref) {
      ThemePref.light => Brightness.light,
      ThemePref.dark => Brightness.dark,
      ThemePref.system => platform,
    };
    return Settings(
      locale: locale,
      textSize: size,
      themePref: pref,
      scheme: scheme,
      reduceMotion: reduceMotion,
    );
  }

  void _refresh() => state = _compute(
        platform: ref.read(platformBrightnessProvider),
        reduceMotion: ref.read(reduceMotionProvider),
      );

  Future<void> setLocale(AppLocale l) async {
    await _prefs.setString(_langKey, l.name);
    _refresh();
  }

  /// Sync preferredLanguage (`"EN"` | `"UR"`) from the backend only when the
  /// device does not have an explicit stored preference yet.
  Future<void> syncFromServerLanguage(String? pref) async {
    if (pref == null || _prefs.containsKey(_langKey)) return;
    final next = pref.toUpperCase() == 'UR' ? AppLocale.ur : AppLocale.en;
    await _prefs.setString(_langKey, next.name);
    _refresh();
  }

  Future<void> setTextSize(TextSize s) async {
    await _prefs.setString(_sizeKey, s.name);
    _refresh();
  }

  Future<void> setThemePref(ThemePref t) async {
    await _prefs.setString(_themeKey, t.name);
    _refresh();
  }
}

final settingsProvider =
    NotifierProvider<SettingsController, Settings>(SettingsController.new);
