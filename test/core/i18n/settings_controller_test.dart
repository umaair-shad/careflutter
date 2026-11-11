import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:caresaath/core/i18n/settings_controller.dart';

Future<ProviderContainer> makeContainer({
  Map<String, Object> prefs = const {},
  Brightness platform = Brightness.light,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  return ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(sp),
    platformBrightnessProvider.overrideWithValue(platform),
  ]);
}

void main() {
  test('defaults: English, LTR, medium text', () async {
    final c = await makeContainer();
    final s = c.read(settingsProvider);
    expect(s.locale, AppLocale.en);
    expect(s.isRTL, isFalse);
    expect(s.textSize, TextSize.medium);
    expect(s.textScale, 1.0);
  });

  test('setLocale(ur) flips RTL and persists', () async {
    final c = await makeContainer();
    await c.read(settingsProvider.notifier).setLocale(AppLocale.ur);
    expect(c.read(settingsProvider).isRTL, isTrue);
    final sp = c.read(sharedPreferencesProvider);
    expect(sp.getString('caresaath.settings.lang'), 'ur');
  });

  test('large text scale is 1.2', () async {
    final c = await makeContainer(prefs: {'caresaath.settings.textSize': 'large'});
    expect(c.read(settingsProvider).textScale, 1.2);
  });

  test('themePref=light resolves scheme to light even on a dark platform', () async {
    final c = await makeContainer(
      prefs: {'caresaath.settings.theme': 'light'},
      platform: Brightness.dark,
    );
    expect(c.read(settingsProvider).scheme, Brightness.light);
  });

  test('themePref=system follows the platform brightness', () async {
    final c = await makeContainer(platform: Brightness.dark);
    expect(c.read(settingsProvider).themePref, ThemePref.system);
    expect(c.read(settingsProvider).scheme, Brightness.dark);
  });
}
