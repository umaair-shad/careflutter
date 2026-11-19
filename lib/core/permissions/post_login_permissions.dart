import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import '../../features/customer/data/customer_providers.dart';
import '../push/push_providers.dart';
import 'permission_setup.dart' show
    checkAllPermissionItems,
    finishPermissionSetup,
    isAutoPromptStep,
    isPermissionSetupDone,
    performPermissionStep,
    permissionSetupVisibleProvider;

/// One-time post-login permission flow:
///
/// 1. Triggers ONLY true native OS dialogs first (notifications, location,
///    microphone, battery optimization) with zero custom modals in front of them.
/// 2. Re-checks live OS flags. If everything is granted, finishes silently.
/// 3. Only if something is still missing (a denied runtime permission, or
///    Settings-only grants like lock-screen calls / overlay / OEM auto-start),
///    shows the clean full-screen Permission Readiness Checklist.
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

  // Keep returning users reachable for incoming calls and refresh stale tokens.
  if (await ref.read(pushServiceProvider).hasPermission()) {
    await _registerDevice(ref, role);
  }

  if (await isPermissionSetupDone(ref)) return;

  final initial = await checkAllPermissionItems(ref);

  // Step 1: Prompt standard runtime permissions (notifications, location, mic).
  // Sensitive system requests like battery optimization are intentionally kept
  // on the readiness checklist so the user sees their full rationale first.
  for (final item in initial) {
    if (!item.isReady && isAutoPromptStep(item.step)) {
      await performPermissionStep(ref, item.step);
    }
  }

  // Step 2: Re-check real OS flags after native dialogs complete.
  final remaining =
      (await checkAllPermissionItems(ref)).where((i) => !i.isReady).toList();
  if (remaining.isEmpty) {
    await finishPermissionSetup(ref);
    return;
  }

  debugPrint(
      '[permissions] showing checklist for ${remaining.length} remaining items');
  ref.read(permissionSetupVisibleProvider.notifier).show();
}

Future<void> _registerDevice(WidgetRef ref, AppRole role) async {
  final dio = role == AppRole.caregiver
      ? ref.read(caregiverDioProvider)
      : ref.read(customerDioProvider);
  await ref.read(pushServiceProvider).register(role.name, dio);
}
