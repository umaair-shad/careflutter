import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../../features/customer/data/customer_providers.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import 'push_service.dart';

final pushServiceProvider = Provider<PushService>((ref) => PushService());

/// Handles messages delivered while the app is in the background/terminated.
/// Notification-type messages are shown by the OS tray automatically; this is
/// the entry point for data-only messages. Must be a top-level function.
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  debugPrint('[push] bg message: ${message.messageId}');
}

/// Binds FCM to the auth lifecycle. Permission is requested only by
/// `wirePostLoginPermissions` in `core/permissions/post_login_permissions.dart`;
/// this listener never shows an OS dialog. On an explicit login the post-login
/// hook registers the device; on a restored session we register only if the
/// user already granted notifications. Sign-out always removes the token.
/// Also refreshes the unread badge/notification lists on a foreground push.
/// Call once from the root widget's build (idempotent via [ref.listen]).
void wirePushLifecycle(WidgetRef ref) {
  final push = ref.read(pushServiceProvider);

  // Foreground pushes → refresh notification surfaces.
  FirebaseMessaging.onMessage.listen((_) {
    ref.invalidate(customerUnreadCountProvider);
  });

  ref.listen<AppRole?>(
    authControllerProvider.select((s) => s.role),
    (prev, role) async {
      if (role == prev) return;
      if (role == null) {
        // AuthController.signOut already unregistered the token while the
        // session was still valid. By this point the stores are cleared, so a
        // second call here would be unauthorised — only observe the change.
        return;
      }
      // No prompt here. A fresh login is registered by the post-login hook;
      // a restored session is registered only with an existing grant.
      if (!await push.hasPermission()) return;
      final dio = role == AppRole.caregiver
          ? ref.read(caregiverDioProvider)
          : ref.read(customerDioProvider);
      await push.register(role.name, dio);
    },
  );
}
