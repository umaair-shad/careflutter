import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:caresaath/core/i18n/messages.dart';
import 'package:caresaath/core/i18n/messages_provider.dart';
import 'package:caresaath/core/i18n/settings_controller.dart';
import 'package:caresaath/core/theme/app_theme.dart';
import 'package:caresaath/features/caregiver/ui/cg_messages_screen.dart';
import 'package:caresaath/features/chat/data/chat_providers.dart';
import 'package:caresaath/features/chat/domain/chat_models.dart';
import 'package:caresaath/features/customer/ui/messages_screen.dart';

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

  final testConvos = [
    Conversation(
      counterpartUserId: 'user_1',
      counterpartName: 'Ayesha Khan',
      caregiverId: 'cg_1',
      bookingIds: ['b_1'],
      unreadCount: 3,
      lastActivityAt: DateTime.now().subtract(const Duration(minutes: 5)),
      lastMessage: ChatMessage(
        id: 'msg_1',
        bookingId: 'b_1',
        senderId: 'user_1',
        type: MessageType.text,
        body: 'Hello, are you arriving soon?',
        createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
      ),
    ),
    Conversation(
      counterpartUserId: 'user_2',
      counterpartName: 'Dr. Bilal Tariq',
      caregiverId: 'cg_1',
      bookingIds: ['b_2'],
      unreadCount: 0,
      lastActivityAt: DateTime.now().subtract(const Duration(days: 1)),
      lastMessage: ChatMessage(
        id: 'msg_2',
        bookingId: 'b_2',
        senderId: 'user_2',
        type: MessageType.text,
        body: 'The prescription has been updated.',
        createdAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
    ),
  ];

  testWidgets('CgMessagesScreen renders distinct conversation cards with previews and unread badges',
      (tester) async {
    final overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      messagesProvider.overrideWithValue(messages),
      conversationsProvider.overrideWith((ref) async => testConvos),
    ];

    await tester.pumpWidget(_wrapScreen(const CgMessagesScreen(), overrides: overrides));
    await tester.pumpAndSettle();

    // Verify contact names are displayed
    expect(find.text('Ayesha Khan'), findsOneWidget);
    expect(find.text('Dr. Bilal Tariq'), findsOneWidget);

    // Verify last message previews
    expect(find.text('Hello, are you arriving soon?'), findsOneWidget);
    expect(find.text('The prescription has been updated.'), findsOneWidget);

    // Verify unread badge pill for unreadCount > 0
    expect(find.text('3'), findsOneWidget);

    // Verify yesterday timestamp label
    expect(find.text('Yesterday'), findsOneWidget);
  });

  testWidgets('MessagesScreen (customer side) renders distinct conversation cards with parity',
      (tester) async {
    final overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      messagesProvider.overrideWithValue(messages),
      conversationsProvider.overrideWith((ref) async => testConvos),
    ];

    await tester.pumpWidget(_wrapScreen(const MessagesScreen(), overrides: overrides));
    await tester.pumpAndSettle();

    // Verify contact names are displayed
    expect(find.text('Ayesha Khan'), findsOneWidget);
    expect(find.text('Dr. Bilal Tariq'), findsOneWidget);

    // Verify last message previews
    expect(find.text('Hello, are you arriving soon?'), findsOneWidget);
    expect(find.text('The prescription has been updated.'), findsOneWidget);

    // Verify unread badge pill for unreadCount > 0
    expect(find.text('3'), findsOneWidget);

    // Verify yesterday timestamp label
    expect(find.text('Yesterday'), findsOneWidget);
  });
}
