import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app/app.dart';
import 'core/theme/app_theme.dart';
import 'core/firebase/firebase_init.dart';
import 'core/push/push_providers.dart';
import 'core/push/push_service.dart';
import 'core/push/push_unregister.dart';
import 'core/i18n/messages.dart';
import 'core/i18n/messages_provider.dart';
import 'core/i18n/settings_controller.dart';
import 'core/network/dio_client.dart';
import 'core/session/secure_storage.dart';
import 'core/session/session_providers.dart';
import 'core/session/session_store.dart';
import 'features/auth/data/auth_api.dart';
import 'features/auth/domain/app_role.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/state/auth_controller.dart';
import 'features/customer/data/customer_providers.dart';
import 'features/caregiver/data/caregiver_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Default to dark status-bar icons (most screens are light); teal banners
  // override to light via AnnotatedRegion.
  SystemChrome.setSystemUIOverlayStyle(kDarkStatusBar);
  // The UI (especially the call screen) is portrait-only. Keep the app in
  // portrait even if the device has auto-rotate on, so a ringing phone does not
  // flip sideways when it is picked up. This does not touch the system setting.
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);
  await initFirebase();
  if (Firebase.apps.isNotEmpty) {
    FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);
  }

  final prefs = await SharedPreferences.getInstance();
  final messages = await loadMessages();

  final kv = FlutterSecureStorageKv();
  final customerStore =
      await SessionStore.create(SessionStore.customerKey, kv: kv);
  final caregiverStore =
      await SessionStore.create(SessionStore.caregiverKey, kv: kv);

  // One token-refreshing Dio per role, shared by that role's auth + feature API.
  final customerDio = createDio(customerStore);
  final caregiverDio = createDio(caregiverStore);

  final repository = AuthRepository(
    customerApi: AuthApi(customerDio),
    caregiverApi: AuthApi(caregiverDio),
    customerStore: customerStore,
    caregiverStore: caregiverStore,
  );

  // Registration and sign-out must share ONE instance: two separate
  // PushService objects each kept their own token cache, so unregister always
  // saw null and the signed-out phone stayed registered for call pushes.
  final pushService = PushService();

  runApp(
    ProviderScope(
      overrides: [
        pushServiceProvider.overrideWithValue(pushService),
        sharedPreferencesProvider.overrideWithValue(prefs),
        messagesProvider.overrideWithValue(messages),
        authRepositoryProvider.overrideWithValue(repository),
        customerDioProvider.overrideWithValue(customerDio),
        caregiverDioProvider.overrideWithValue(caregiverDio),
        // Unregister FCM before auth state clears the tokens.
        pushUnregisterProvider.overrideWithValue((role) async {
          final dio =
              role == AppRole.caregiver ? caregiverDio : customerDio;
          await pushService.unregister(dio);
        }),
        customerSessionStoreProvider.overrideWithValue(customerStore),
        caregiverSessionStoreProvider.overrideWithValue(caregiverStore),
      ],
      child: const CareSaathApp(),
    ),
  );
}
