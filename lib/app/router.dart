import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/i18n/settings_controller.dart' show sharedPreferencesProvider;
import '../features/_placeholder/role_home_placeholder.dart';
import '../features/auth/domain/app_role.dart';
import '../features/auth/state/auth_controller.dart';
import '../features/auth/ui/intro_screen.dart';
import '../features/auth/ui/login_screen.dart';
import '../features/auth/ui/signup_screen.dart';
import '../features/auth/ui/splash_screen.dart';
import '../features/auth/ui/welcome_screen.dart';

const String introSeenKey = 'caresaath.introSeen';

const _authRoutes = {'/intro', '/welcome', '/login', '/signup'};

/// Pure redirect policy (unit-tested). Returns the location to redirect to, or
/// null to stay. Mirrors RN `RootNavigator`.
String? authRedirect({
  required AuthState state,
  required bool introSeen,
  required String location,
}) {
  if (state.booting || state.bootError != null) {
    return location == '/splash' ? null : '/splash';
  }
  if (state.role == null) {
    if (_authRoutes.contains(location)) return null;
    return introSeen ? '/welcome' : '/intro';
  }
  final home = state.role == AppRole.customer ? '/customer' : '/caregiver';
  return location == home ? null : home;
}

/// Builds the app router. Role trees (tabs/stacks) are filled in P2/P3; here the
/// signed-in destinations are placeholders.
GoRouter buildRouter(Ref ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, __) => refresh.value++);
  final prefs = ref.read(sharedPreferencesProvider);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, goState) => authRedirect(
      state: ref.read(authControllerProvider),
      introSeen: prefs.getBool(introSeenKey) ?? false,
      location: goState.uri.path,
    ),
    routes: [
      GoRoute(path: '/splash', builder: (c, s) => const SplashScreen()),
      GoRoute(path: '/intro', builder: (c, s) => const IntroScreen()),
      GoRoute(path: '/welcome', builder: (c, s) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (c, s) => const SignupScreen()),
      GoRoute(path: '/customer', builder: (c, s) => const RoleHomePlaceholder()),
      GoRoute(path: '/caregiver', builder: (c, s) => const RoleHomePlaceholder()),
    ],
  );
}
