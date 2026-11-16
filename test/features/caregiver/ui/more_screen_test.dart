import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:caresaath/core/i18n/messages.dart';
import 'package:caresaath/core/i18n/messages_provider.dart';
import 'package:caresaath/core/i18n/settings_controller.dart';
import 'package:caresaath/core/theme/app_theme.dart';
import 'package:caresaath/features/auth/domain/app_role.dart';
import 'package:caresaath/features/auth/domain/me.dart';
import 'package:caresaath/features/auth/state/auth_controller.dart';
import 'package:caresaath/features/caregiver/ui/more_screen.dart';
import 'package:caresaath/features/caregiver/ui/today_screen.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController(this._initial);
  final AuthState _initial;

  @override
  AuthState build() => _initial;

  @override
  Future<void> signOut() async {}
}

Widget _wrapScreen(Widget child, {required List<dynamic> overrides}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: AppTheme.light(),
      home: child,
    ),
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

  testWidgets('MoreScreen renders Identity card, online banner, and grouped sections',
      (tester) async {
    final me = const Me(
      id: 'cg_123',
      phone: '+923001234567',
      role: 'CAREGIVER',
      fullName: 'Sana Tariq',
    );

    final overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      messagesProvider.overrideWithValue(messages),
      authControllerProvider.overrideWith(
          () => _FakeAuthController(AuthState(booting: false, role: AppRole.caregiver, me: me))),
      cgShareStatusProvider.overrideWith((ref) async => true),
    ];

    await tester.pumpWidget(_wrapScreen(const MoreScreen(), overrides: overrides));
    await tester.pumpAndSettle();

    // Verify Title
    expect(find.text('More'), findsOneWidget);

    // Verify Identity Card
    expect(find.text('Sana Tariq'), findsOneWidget);
    expect(find.text('My profile'), findsOneWidget);

    // Verify Online Banner
    expect(find.text("You're online and visible for requests"), findsOneWidget);

    // Verify Toggles
    expect(find.text('Available now'), findsOneWidget);
    expect(find.text('Share live location'), findsOneWidget);

    // Verify Section Headers
    expect(find.text('WORK'), findsOneWidget);
    expect(find.text('ALERTS'), findsOneWidget);
    expect(find.text('SUPPORT'), findsOneWidget);

    // Verify WORK Section items
    expect(find.text('Earnings'), findsOneWidget);
    expect(find.text('Availability'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);

    // Verify ALERTS Section items
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Notification preferences'), findsOneWidget);

    // Verify SUPPORT Section items
    expect(find.text('Help & support'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets('MoreScreen displays offline state banner when cgShareStatus is false',
      (tester) async {
    final me = const Me(
      id: 'cg_123',
      phone: '+923001234567',
      role: 'CAREGIVER',
      fullName: 'Sana Tariq',
    );

    final overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      messagesProvider.overrideWithValue(messages),
      authControllerProvider.overrideWith(
          () => _FakeAuthController(AuthState(booting: false, role: AppRole.caregiver, me: me))),
      cgShareStatusProvider.overrideWith((ref) async => false),
    ];

    await tester.pumpWidget(_wrapScreen(const MoreScreen(), overrides: overrides));
    await tester.pumpAndSettle();

    expect(find.text("You're offline"), findsOneWidget);
  });

  testWidgets('QuickTiles renders 4 colorful squircle pills with distinct icons',
      (tester) async {
    final overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      messagesProvider.overrideWithValue(messages),
    ];

    await tester.pumpWidget(_wrapScreen(
      Consumer(
        builder: (context, ref, _) =>
            QuickTiles(t: ref.watch(translateProvider), ref: ref),
      ),
      overrides: overrides,
    ));
    await tester.pumpAndSettle();

    expect(find.text('My Schedule'), findsOneWidget);
    expect(find.text('My Patients'), findsOneWidget);
    expect(find.text('Clinical Notes'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);

    // Verify colorful tinted backgrounds exist
    final containers = tester.widgetList<Container>(find.byType(Container));
    final decorations = containers
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .toList();

    expect(
        decorations.any((d) => d.color == const Color(0xFFEFF6FF)), isTrue); // Blue
    expect(
        decorations.any((d) => d.color == const Color(0xFFF3E8FF)), isTrue); // Purple
    expect(
        decorations.any((d) => d.color == const Color(0xFFECFDF5)), isTrue); // Emerald
    expect(
        decorations.any((d) => d.color == const Color(0xFFFFFBEB)), isTrue); // Amber
  });
}
