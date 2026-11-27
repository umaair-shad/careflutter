import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:caresaath/core/i18n/messages.dart';
import 'package:caresaath/core/i18n/messages_provider.dart';
import 'package:caresaath/core/i18n/settings_controller.dart';
import 'package:caresaath/core/theme/app_theme.dart';
import 'package:caresaath/features/settings/ui/settings_screen.dart';

Widget _wrapScreen(Widget child, {required List<dynamic> overrides}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(theme: AppTheme.light(), home: child),
  );
}

void main() {
  late Map<String, MessageTree> messages;
  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    messages = await loadMessages();
  });

  testWidgets(
    'SettingsScreen displays Theme, App language and Text size controls',
    (tester) async {
      final overrides = [
        sharedPreferencesProvider.overrideWithValue(prefs),
        messagesProvider.overrideWithValue(messages),
      ];

      await tester.pumpWidget(
        _wrapScreen(const SettingsScreen(), overrides: overrides),
      );
      await tester.pumpAndSettle();

      // Verify Title
      expect(find.text('Settings'), findsOneWidget);

      // Verify Theme controls
      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);

      // Verify App Language controls
      expect(find.text('App language'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('اردو'), findsOneWidget);

      // Verify Text Size controls
      expect(find.text('Text size'), findsOneWidget);
      expect(find.text('Small'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('Large'), findsOneWidget);

      // Verify Permissions and App Lock controls
      expect(find.text('App permissions'), findsOneWidget);
      expect(find.text('Biometric app lock'), findsOneWidget);
    },
  );

  testWidgets('Theme selection persists an explicit dark preference', (
    tester,
  ) async {
    final overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      messagesProvider.overrideWithValue(messages),
    ];

    await tester.pumpWidget(
      _wrapScreen(const SettingsScreen(), overrides: overrides),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(prefs.getString('caresaath.settings.theme'), 'dark');
  });

  testWidgets('SettingsScreen allows switching language to Urdu and back', (
    tester,
  ) async {
    final overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      messagesProvider.overrideWithValue(messages),
    ];

    await tester.pumpWidget(
      _wrapScreen(const SettingsScreen(), overrides: overrides),
    );
    await tester.pumpAndSettle();

    // Tap Urdu
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();

    // Verify preference updated in SharedPreferences
    expect(prefs.getString('caresaath.settings.lang'), 'ur');

    // Tap English back
    await tester.tap(find.text('انگریزی'));
    await tester.pumpAndSettle();

    expect(prefs.getString('caresaath.settings.lang'), 'en');
  });
}
