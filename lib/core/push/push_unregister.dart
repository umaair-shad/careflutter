import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/domain/app_role.dart';

/// Unregisters this device's FCM token **while the session is still valid**.
///
/// Defaults to a no-op so unit tests don't need a real Dio. `main` overrides it
/// with a call to `PushService.unregister` using the signed-in role's Dio.
final pushUnregisterProvider =
    Provider<Future<void> Function(AppRole role)>((ref) => (_) async {});
