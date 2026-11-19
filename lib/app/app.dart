import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/i18n/settings_controller.dart';
import '../core/location/location_gate.dart';
import '../core/permissions/permission_setup_screen.dart';
import '../core/permissions/post_login_permissions.dart';
import '../core/push/push_providers.dart';
import '../core/realtime/realtime_invalidation.dart';
import '../core/realtime/realtime_service.dart';
import '../core/security/app_lock_gate.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/state/auth_controller.dart';
import '../features/calling/call_controller.dart';
import '../features/calling/ui/call_screen.dart';
import 'router.dart';

/// The router, rebuilt once per app and refreshed on auth changes.
final routerProvider = Provider<GoRouter>((ref) => buildRouter(ref));

ThemeMode _themeMode(ThemePref p) => switch (p) {
      ThemePref.system => ThemeMode.system,
      ThemePref.light => ThemeMode.light,
      ThemePref.dark => ThemeMode.dark,
    };

class CareSaathApp extends ConsumerStatefulWidget {
  const CareSaathApp({super.key});

  @override
  ConsumerState<CareSaathApp> createState() => _CareSaathAppState();
}

class _CareSaathAppState extends ConsumerState<CareSaathApp> {
  @override
  void initState() {
    super.initState();
    // Restore the last session once providers are ready.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authControllerProvider.notifier).boot();
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(routerProvider);
    // Register/unregister this device for FCM as the signed-in role changes.
    wirePushLifecycle(ref);
    // Notification + live-location prompts, strictly after a successful login.
    wirePostLoginPermissions(ref);
    // Open/close the realtime socket with the session.
    wireRealtimeLifecycle(ref);
    // Backend events must invalidate cached screens (booking counts, badges,
    // chats, profile photos) so web changes appear here without a reload.
    wireRealtimeInvalidation(ref);

    return MaterialApp.router(
      title: 'CareSaath',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode(settings.themePref),
      routerConfig: router,
      builder: (context, child) => Directionality(
        textDirection:
            settings.isRTL ? TextDirection.rtl : TextDirection.ltr,
        child: _CallOverlayHost(
          child: AppLockGate(
            child: PermissionSetupScreen(child: LocationGate(child: child!)),
          ),
        ),
      ),
    );
  }
}

/// Mounts the full-screen [CallScreen] above the whole app whenever a voice call
/// is in any non-idle phase (incoming / outgoing / connecting / active / ended).
/// A [Consumer] keeps the rebuild scoped to the call phase so the rest of the app
/// is untouched; the existing [Directionality] wrapper stays above this.
class _CallOverlayHost extends StatelessWidget {
  const _CallOverlayHost({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Consumer(
          builder: (context, ref, _) {
            final phase =
                ref.watch(callControllerProvider.select((s) => s.phase));
            if (phase == CallPhase.idle) return const SizedBox.shrink();
            return const Positioned.fill(child: CallScreen());
          },
        ),
      ],
    );
  }
}
