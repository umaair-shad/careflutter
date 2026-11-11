import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/i18n/settings_controller.dart';
import '../core/push/push_providers.dart';
import '../core/realtime/realtime_service.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/state/auth_controller.dart';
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
    // Open/close the realtime socket with the session.
    wireRealtimeLifecycle(ref);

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
        child: child!,
      ),
    );
  }
}
