import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import '../../features/customer/data/customer_providers.dart';
import '../push/push_providers.dart';
import 'permission_setup.dart' show
    finishPermissionSetup,
    isPermissionSetupDone,
    needsCustomPrompt,
    performPermissionStep,
    pendingPermissionSteps,
    permissionSetupVisibleProvider;

/// One-time setup for the permissions a closed-app emergency call depends on.
///
/// Two entry points, both harmless to repeat:
///  * a real sign-in/sign-up (`signInEpoch` only increments there), and
///  * a restored session right after `boot()` finishes — a user who is already
///    logged in still needs the MIUI/lock-screen grants and a fresh device
///    registration, and must not be forced to log out to get them.
///
/// Splash/welcome/signed-out states never trigger it.
void wirePostLoginPermissions(WidgetRef ref) {
  ref.listen<int>(
    authControllerProvider.select((s) => s.signInEpoch),
    (prev, epoch) async {
      // epoch 0 = boot restore / signed out; the booting listener handles that.
      if (epoch == 0 || epoch == prev) return;
      await _maybeStartSetup(ref);
    },
  );

  ref.listen<bool>(
    authControllerProvider.select((s) => s.booting),
    (prev, booting) async {
      if (prev != true || booting) return;
      await _maybeStartSetup(ref);
    },
  );
}

Future<void> _maybeStartSetup(WidgetRef ref) async {
  final role = ref.read(authControllerProvider.select((s) => s.role));
  if (role == null) return;

  // A returning user with an existing grant must stay reachable for calls even
  // though they will never see an OS prompt again. This also refreshes a device
  // token that a sign-out (or a stale backend row) may have dropped.
  if (await ref.read(pushServiceProvider).hasPermission()) {
    await _registerDevice(ref, role);
  }

  if (await isPermissionSetupDone(ref)) return;
  final pending = await pendingPermissionSteps(ref);

  // Notifications, battery optimisation and location already have an Android
  // dialog. Ask for them directly, one after another — no custom sheet, no
  // arrows or underlines in front of the real OS prompt.
  for (final step in pending) {
    if (!needsCustomPrompt(step)) await performPermissionStep(ref, step);
  }

  final custom = pending.where(needsCustomPrompt).toList();
  if (custom.isEmpty) {
    await finishPermissionSetup(ref);
    return;
  }
  debugPrint('[permissions] setup needed for ${custom.length} OEM steps');
  ref.read(permissionSetupVisibleProvider.notifier).show();
}

Future<void> _registerDevice(WidgetRef ref, AppRole role) async {
  final dio = role == AppRole.caregiver
      ? ref.read(caregiverDioProvider)
      : ref.read(customerDioProvider);
  await ref.read(pushServiceProvider).register(role.name, dio);
}
