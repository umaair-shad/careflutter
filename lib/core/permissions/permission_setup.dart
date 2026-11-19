import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import '../../features/customer/data/customer_providers.dart';
import '../i18n/settings_controller.dart' show sharedPreferencesProvider;
import '../location/location_service.dart';
import '../push/local_notifications.dart' show
    canOpenAutostartSettings,
    ensureCallScreenPermission,
    ensureOverlayPermission,
    isOemDevice,
    needsCallScreenPermission,
    openAutostartSettings,
    needsOverlayPermission;
import '../push/push_providers.dart';

/// The one-time, post-login permission checklist. Deliberately small: every
/// item here directly protects a closed-app emergency call (or the doorstep
/// ETA). Anything unrelated is left out so the user is not prompted to death.
enum PermissionStep {
  notifications,
  callScreen,
  battery,
  autostart,
  overlay,
  location,
}

// Bump whenever a step is added, so already-set-up users are shown the new
// grants (e.g. MIUI lock-screen/overlay) without having to log out.
const _setupVersion = '6';
const _setupKey = 'caresaath.app.permissionSetupVersion';

/// Flipped by the post-login hook; the overlay mounted in app.dart watches it.
class PermissionSetupVisibility extends Notifier<bool> {
  @override
  bool build() => false;

  void show() => state = true;
  void hide() => state = false;
}

final permissionSetupVisibleProvider =
    NotifierProvider<PermissionSetupVisibility, bool>(
        PermissionSetupVisibility.new);

Future<bool> isPermissionSetupDone(WidgetRef ref) async =>
    ref.read(sharedPreferencesProvider).getString(_setupKey) == _setupVersion;

Future<void> finishPermissionSetup(WidgetRef ref) async {
  await ref.read(sharedPreferencesProvider).setString(_setupKey, _setupVersion);
  ref.read(permissionSetupVisibleProvider.notifier).hide();
}

/// Only steps that are still missing are shown — the rest are silently passed.
Future<List<PermissionStep>> pendingPermissionSteps(WidgetRef ref) async {
  final steps = <PermissionStep>[];
  final oem = await isOemDevice();
  if (!await ref.read(pushServiceProvider).hasPermission()) {
    steps.add(PermissionStep.notifications);
  }
  if (await needsCallScreenPermission()) steps.add(PermissionStep.callScreen);
  if (!(await Permission.ignoreBatteryOptimizations.status.isGranted)) {
    steps.add(PermissionStep.battery);
  }
  // On MIUI/ColorOS/etc. these two are hidden behind vendor toggles that no
  // readable OS flag reports. Always walk the user through them on an OEM
  // phone; on stock Android only offer them when a real settings page exists.
  if (oem || await canOpenAutostartSettings()) {
    steps.add(PermissionStep.autostart);
  }
  // MIUI keeps "show on lock screen" and "display pop-up windows" separate
  // from Android's overlay flag, so `canDrawOverlays` is not a reliable signal.
  if (oem || await needsOverlayPermission()) steps.add(PermissionStep.overlay);
  final locationEnabled = await ref.read(locationServiceProvider).isEnabled();
  final locationPerm = await Geolocator.checkPermission();
  if (!locationEnabled ||
      locationPerm == LocationPermission.denied ||
      locationPerm == LocationPermission.deniedForever) {
    steps.add(PermissionStep.location);
  }
  return steps;
}

/// Runtime permissions have their own Android dialog, so they are requested
/// directly after login with no custom UI in front of them. Only the OEM
/// toggles — which have no OS prompt — need our own explanation dialog.
bool needsCustomPrompt(PermissionStep step) =>
    step == PermissionStep.callScreen ||
    step == PermissionStep.autostart ||
    step == PermissionStep.overlay;

/// Performs the OS action for one step. Never throws: a failed prompt must not
/// block the remaining steps or the login itself.
Future<void> performPermissionStep(WidgetRef ref, PermissionStep step) async {
  try {
    if (step == PermissionStep.notifications) {
      final granted = await ref.read(pushServiceProvider).requestPermission();
      final role = ref.read(authControllerProvider).role;
      if (granted && role != null) {
        final dio = role == AppRole.caregiver
            ? ref.read(caregiverDioProvider)
            : ref.read(customerDioProvider);
        await ref.read(pushServiceProvider).register(role.name, dio);
      }
    } else if (step == PermissionStep.callScreen) {
      await ensureCallScreenPermission();
    } else if (step == PermissionStep.battery) {
      await Permission.ignoreBatteryOptimizations.request();
    } else if (step == PermissionStep.autostart) {
      await openAutostartSettings();
    } else if (step == PermissionStep.overlay) {
      await ensureOverlayPermission();
    } else if (step == PermissionStep.location) {
      await _requestLocation();
    }
  } catch (e) {
    // ignore: avoid_print
    print('[permissions] step $step failed: $e');
  }
}

Future<void> _requestLocation() async {
  final serviceOn = await Geolocator.isLocationServiceEnabled();
  if (!serviceOn) {
    await Geolocator.openLocationSettings();
    return;
  }
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.deniedForever) {
    await openAppSettings();
    return;
  }
  if (perm == LocationPermission.denied) {
    perm = await Geolocator.requestPermission();
  }
}
