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
import 'package:caresaath/features/customer/ui/account_screen.dart';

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
    'AccountScreen renders Identity card, grouped sections, and role parity',
    (tester) async {
      const me = Me(
        id: 'cu_123',
        phone: '+923007654321',
        role: 'CUSTOMER',
        fullName: 'Ahmad Khan',
      );

      final overrides = [
        sharedPreferencesProvider.overrideWithValue(prefs),
        messagesProvider.overrideWithValue(messages),
        authControllerProvider.overrideWith(
          () => _FakeAuthController(
            const AuthState(booting: false, role: AppRole.customer, me: me),
          ),
        ),
      ];

      await tester.pumpWidget(
        _wrapScreen(const AccountScreen(), overrides: overrides),
      );
      await tester.pumpAndSettle();

      // Verify Title
      expect(find.text('Account'), findsOneWidget);

      // Identity card renders the name inside a role-styled rich Text span.
      expect(find.textContaining('Ahmad Khan'), findsOneWidget);

      // Verify Section Headers
      expect(find.text('CARE & SERVICES'), findsOneWidget);
      expect(find.text('ALERTS'), findsOneWidget);
      expect(find.text('PREFERENCES'), findsOneWidget);
      expect(find.text('SUPPORT'), findsOneWidget);

      // Verify CARE & SERVICES items
      expect(find.text('My patients'), findsOneWidget);
      expect(find.text('Saved addresses'), findsOneWidget);
      expect(find.text('Payments'), findsOneWidget);
      expect(find.text('Disputes'), findsOneWidget);

      // Verify ALERTS items
      expect(find.text('Notifications'), findsOneWidget);

      // Verify PREFERENCES items: Edit profile, Notification preferences, Settings
      expect(find.text('Edit profile'), findsWidgets);
      expect(find.text('Notification preferences'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Language toggle MUST NOT be in AccountScreen (only in SettingsScreen)
      expect(find.text('Language'), findsNothing);
      expect(find.text('App language'), findsNothing);

      // Verify SUPPORT items: Help, Terms, Privacy, Sign out (no About/Contact)
      expect(find.text('Help & support'), findsOneWidget);
      expect(find.text('Terms of Service'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('About'), findsNothing);
      expect(find.text('Contact'), findsNothing);
      expect(find.text('Sign out'), findsOneWidget);
    },
  );
}
