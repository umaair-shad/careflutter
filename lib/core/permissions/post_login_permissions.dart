import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import '../../features/customer/data/customer_providers.dart';
import '../location/location_service.dart';
import '../push/local_notifications.dart';
import '../push/push_providers.dart';

/// One-time permission setup that runs **only after a successful login**.
///
/// The OS notification and live-location prompts are user-visible, intrusive
/// things. They used to fire on any auth-role change, which included restoring
/// a saved session while the splash screen was still up. Wiring them to
/// [AuthState.signInEpoch] instead means they happen exactly once, right after
/// the OTP verify succeeds — never on splash, welcome, or onboarding.
///
/// Call once from the root widget (idempotent via [ref.listen]).
void wirePostLoginPermissions(WidgetRef ref) {
  ref.listen<int>(
    authControllerProvider.select((s) => s.signInEpoch),
    (prev, epoch) async {
      // epoch 0 = no explicit sign-in yet (boot restore / signed out).
      if (epoch == 0 || epoch == prev) return;
      final role = ref.read(authControllerProvider.select((s) => s.role));
      if (role == null) return;

      // Notifications first: this is the Android 13 POST_NOTIFICATIONS prompt.
      final granted = await ref.read(pushServiceProvider).requestPermission();
      if (granted) {
        // Emergency calls must be able to open over the lock screen (Android 14+).
        await ensureCallScreenPermission();
        await _registerDevice(ref, role);
      } else {
        debugPrint('[permissions] notification permission denied');
      }

      // Live location: one prompt here. The GPS is only used while a visit is
      // in progress (arrival distance/ETA); it is never written to the profile.
      await ref.read(locationServiceProvider).requestPermission();
    },
  );
}

Future<void> _registerDevice(WidgetRef ref, AppRole role) async {
  final dio = role == AppRole.caregiver
      ? ref.read(caregiverDioProvider)
      : ref.read(customerDioProvider);
  await ref.read(pushServiceProvider).register(role.name, dio);
}
