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
    testWidgets(
      'shows the same three controls in ${brightness.name} mode with no profile icon',
      (tester) async {
        await tester.pumpWidget(
          _pumpHeader(prefs: prefs, brightness: brightness),
        );
        await tester.pumpAndSettle();

        // Logo + wordmark + greeting/name/subtitle.
        expect(find.byType(LogoMark), findsOneWidget);
        expect(find.byType(Wordmark), findsOneWidget);
        expect(find.text('Good morning,'), findsOneWidget);
        expect(find.text('Sana Tariq'), findsOneWidget);
        expect(find.text('Here is your day'), findsOneWidget);

        // Settings controls now live in SettingsScreen; the header keeps only
        // the notification bell so both roles share one clean top bar.
        expect(find.byType(HeaderControl), findsNothing);
        expect(find.byType(ThemeToggle), findsNothing);
        expect(find.byType(LangToggle), findsNothing);
        expect(
          find.bySemanticsLabel(RegExp(r'^Notifications')),
          findsOneWidget,
        );

        // The profile avatar shortcut was intentionally removed from the header.
        expect(find.byType(Avatar), findsNothing);
      },
    );
  }

  testWidgets('notification badge shows the unread count', (tester) async {
    await tester.pumpWidget(
      _pumpHeader(prefs: prefs, brightness: Brightness.light, unread: 3),
    );
    await tester.pumpAndSettle();
    expect(find.text('3'), findsOneWidget);
  });
}
