import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:caresaath/core/i18n/settings_controller.dart';
import 'package:caresaath/core/theme/app_theme.dart';
import 'package:caresaath/shared/widgets/home_header.dart';
import 'package:caresaath/shared/widgets/logo.dart';
import 'package:caresaath/shared/widgets/premium.dart';
import 'package:caresaath/shared/widgets/theme_toggle.dart';

Widget _pumpHeader({
  required SharedPreferences prefs,
  required Brightness brightness,
  int unread = 0,
}) {
  final theme = brightness == Brightness.dark
      ? AppTheme.dark()
      : AppTheme.light();
  return ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(
      theme: theme,
      home: Scaffold(
        body: HomeHeader(
          greeting: 'Good morning',
          name: 'Sana Tariq',
          subtitle: 'Here is your day',
          notificationRoute: '/notifications',
          unreadCount: unread,
        ),
      ),
    ),
  );
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  for (final brightness in Brightness.values) {
    testWidgets('shows the same three controls in ${brightness.name} mode with no profile icon',
        (tester) async {
      await tester.pumpWidget(_pumpHeader(prefs: prefs, brightness: brightness));
      await tester.pumpAndSettle();

      // Logo + wordmark + greeting/name/subtitle.
      expect(find.byType(LogoMark), findsOneWidget);
      expect(find.byType(Wordmark), findsOneWidget);
      expect(find.text('Good morning,'), findsOneWidget);
      expect(find.text('Sana Tariq'), findsOneWidget);
      expect(find.text('Here is your day'), findsOneWidget);

      // Theme · language · notifications — and nothing else.
      expect(find.byType(HeaderControl), findsNWidgets(3));

      // The profile avatar shortcut was intentionally removed from the header.
      expect(find.byType(Avatar), findsNothing);
    });
  }

  testWidgets('notification badge shows the unread count', (tester) async {
    await tester.pumpWidget(_pumpHeader(
        prefs: prefs, brightness: Brightness.light, unread: 3));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('theme toggle persists an explicit light/dark preference',
      (tester) async {
    await tester.pumpWidget(_pumpHeader(
        prefs: prefs, brightness: Brightness.light));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ThemeToggle));
    await tester.pumpAndSettle();
    expect(prefs.getString('caresaath.settings.theme'), 'dark');
  });

  testWidgets('language toggle persists the target locale', (tester) async {
    await tester.pumpWidget(_pumpHeader(
        prefs: prefs, brightness: Brightness.light));
    await tester.pumpAndSettle();

    expect(find.text('اردو'), findsOneWidget);
    await tester.tap(find.byType(LangToggle));
    await tester.pumpAndSettle();
    expect(prefs.getString('caresaath.settings.lang'), 'ur');
  });
}
