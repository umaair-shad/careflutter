import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import '../../features/customer/data/customer_providers.dart';
import '../i18n/settings_controller.dart' show sharedPreferencesProvider;
import '../push/local_notifications.dart' show
    canOpenAutostartSettings,
    ensureCallScreenPermission,
    ensureOverlayPermission,
    isOemDevice,
    needsCallScreenPermission,
    needsOverlayPermission,
    openAutostartSettings;
import '../push/push_providers.dart';

/// Permissions CareSaath relies on for real-time emergency calls, voice audio,
/// and live visit ETA.
enum PermissionStep {
  notifications,
  location,
  microphone,
  battery,
  callScreen,
  overlay,
  autostart,
}

/// Live verification state of a single permission item.
enum PermissionItemStatus {
  /// Confirmed granted by the OS.
  granted,

  /// Not yet granted — can be requested via native dialog or OS settings.
  pending,

  /// User previously selected "Don't ask again" — must be enabled in App Settings.
  permanentlyDenied,

  /// OEM auto-start has no readable OS flag; marked reviewed once the user
  /// returns from the OEM settings page.
  reviewed,
}

/// One row in the permission readiness checklist.
class PermissionItem {
  const PermissionItem({
    required this.step,
    required this.status,
  });

  final PermissionStep step;
  final PermissionItemStatus status;

  bool get isReady =>
      status == PermissionItemStatus.granted ||
      status == PermissionItemStatus.reviewed;
}

// Bump whenever a step is added so existing users see newly required grants
// without having to sign out.
const _setupVersion = '7';
const _setupKey = 'caresaath.app.permissionSetupVersion';
const _autostartReviewedKey = 'caresaath.app.autostartReviewed';

/// Controls whether the full-screen permission readiness checklist is mounted.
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

Future<void> markAutostartReviewed(WidgetRef ref) async {
  await ref.read(sharedPreferencesProvider).setBool(_autostartReviewedKey, true);
}

/// True for permissions that trigger a real native Android/iOS pop-up dialog.
bool isNativeDialogStep(PermissionStep step) =>
    step == PermissionStep.notifications ||
    step == PermissionStep.location ||
    step == PermissionStep.microphone ||
    step == PermissionStep.battery;

/// True for standard runtime permissions that can be requested right after login.
/// Battery optimization is intentionally excluded here so the user sees its full
/// title and rationale on the readiness checklist before the OS prompt appears.
bool isAutoPromptStep(PermissionStep step) =>
    step == PermissionStep.notifications ||
    step == PermissionStep.location ||
    step == PermissionStep.microphone;

/// True for Android special/OEM permissions that must open a Settings screen.
bool isSettingsStep(PermissionStep step) => !isNativeDialogStep(step);

/// Kept for compatibility with callers checking whether a step needs UI context.
bool needsCustomPrompt(PermissionStep step) => isSettingsStep(step);

/// Checks every permission applicable on this device and returns its live OS
/// status. Safe to call repeatedly (e.g. on `AppLifecycleState.resumed`).
Future<List<PermissionItem>> checkAllPermissionItems(WidgetRef ref) async {
  final items = <PermissionItem>[];
  final isAndroid = !kIsWeb && Platform.isAndroid;

  // 1. Notifications (native dialog on Android 13+ / iOS)
  final notifGranted = await ref.read(pushServiceProvider).hasPermission();
  PermissionItemStatus notifStatus;
  if (notifGranted) {
    notifStatus = PermissionItemStatus.granted;
  } else if (isAndroid && await Permission.notification.isPermanentlyDenied) {
    notifStatus = PermissionItemStatus.permanentlyDenied;
  } else {
    notifStatus = PermissionItemStatus.pending;
  }
  items.add(PermissionItem(
    step: PermissionStep.notifications,
    status: notifStatus,
  ));

  // 2. Location (native dialog)
  final locPerm = await Geolocator.checkPermission();
  final locStatus = switch (locPerm) {
    LocationPermission.always || LocationPermission.whileInUse =>
      PermissionItemStatus.granted,
    LocationPermission.deniedForever => PermissionItemStatus.permanentlyDenied,
    _ => PermissionItemStatus.pending,
  };
  items.add(PermissionItem(step: PermissionStep.location, status: locStatus));

  // 3. Microphone (native dialog — voice calls & voice messages)
  final micStatus = await Permission.microphone.status;
  items.add(PermissionItem(
    step: PermissionStep.microphone,
    status: micStatus.isGranted
        ? PermissionItemStatus.granted
        : micStatus.isPermanentlyDenied
            ? PermissionItemStatus.permanentlyDenied
            : PermissionItemStatus.pending,
  ));

  if (!isAndroid) return items;

  // 4. Battery optimization exemption (native Android dialog when declared in manifest)
  final batteryGranted =
      await Permission.ignoreBatteryOptimizations.status.isGranted;
  items.add(PermissionItem(
    step: PermissionStep.battery,
    status: batteryGranted
        ? PermissionItemStatus.granted
        : PermissionItemStatus.pending,
  ));

  // 5. Full-screen calls on lock screen (Android 14+ verifiable OS flag)
  if (await needsCallScreenPermission()) {
    items.add(const PermissionItem(
      step: PermissionStep.callScreen,
      status: PermissionItemStatus.pending,
    ));
  }

  // 6. Display over other apps (verifiable via Settings.canDrawOverlays)
  final overlayNeeded = await needsOverlayPermission();
  if (overlayNeeded) {
    items.add(const PermissionItem(
      step: PermissionStep.overlay,
      status: PermissionItemStatus.pending,
    ));
  }

  // 7. OEM Auto-Start (Xiaomi/MIUI, Oppo/ColorOS, Vivo, Huawei, OnePlus)
  final oem = await isOemDevice();
  if (oem || await canOpenAutostartSettings()) {
    final reviewed =
        ref.read(sharedPreferencesProvider).getBool(_autostartReviewedKey) ??
            false;
    items.add(PermissionItem(
      step: PermissionStep.autostart,
      status: reviewed
          ? PermissionItemStatus.reviewed
          : PermissionItemStatus.pending,
    ));
  }

  return items;
}

/// Returns only the steps that are not yet granted/reviewed.
Future<List<PermissionStep>> pendingPermissionSteps(WidgetRef ref) async {
  final items = await checkAllPermissionItems(ref);
  return items.where((i) => !i.isReady).map((i) => i.step).toList();
}

/// Performs the native OS dialog or settings navigation for one step.
/// Never throws so a single failed prompt never blocks setup or login.
Future<void> performPermissionStep(WidgetRef ref, PermissionStep step) async {
  try {
    switch (step) {
      case PermissionStep.notifications:
        final status = await Permission.notification.status;
        if (status.isPermanentlyDenied) {
          await openAppSettings();
          return;
        }
        final granted = await ref.read(pushServiceProvider).requestPermission();
        final role = ref.read(authControllerProvider).role;
        if (granted && role != null) {
          final dio = role == AppRole.caregiver
              ? ref.read(caregiverDioProvider)
              : ref.read(customerDioProvider);
          await ref.read(pushServiceProvider).register(role.name, dio);
        }
      case PermissionStep.location:
        await _requestLocation();
      case PermissionStep.microphone:
        final status = await Permission.microphone.status;
        if (status.isPermanentlyDenied) {
          await openAppSettings();
          return;
        }
        await Permission.microphone.request();
      case PermissionStep.battery:
        await Permission.ignoreBatteryOptimizations.request();
      case PermissionStep.callScreen:
        await ensureCallScreenPermission();
      case PermissionStep.overlay:
        await ensureOverlayPermission();
      case PermissionStep.autostart:
        await openAutostartSettings();
    }
  } catch (e) {
    debugPrint('[permissions] step $step failed: $e');
  }
}

/// Requests only the runtime location permission via Android/iOS's native dialog.
/// If GPS itself is switched off, [LocationGate] handles turning it on cleanly.
Future<void> _requestLocation() async {
  final perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.deniedForever) {
    await openAppSettings();
    return;
  }
  if (perm == LocationPermission.denied) {
    await Geolocator.requestPermission();
  }
}
