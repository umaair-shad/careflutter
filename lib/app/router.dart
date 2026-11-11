import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/_placeholder/role_home_placeholder.dart';
import '../features/auth/domain/app_role.dart';
import '../features/auth/state/auth_controller.dart';
import '../features/auth/ui/login_screen.dart';
import '../features/auth/ui/signup_screen.dart';
import '../features/auth/ui/splash_screen.dart';
import '../features/auth/ui/welcome_screen.dart';
import '../features/customer/ui/customer_shell.dart';

const _authRoutes = {'/welcome', '/login', '/signup'};

/// Pure redirect policy (unit-tested). Returns the location to redirect to, or
/// null to stay. Signed out → the role-choice (Welcome) page; signed in → that
/// role's app.
String? authRedirect({
  required AuthState state,
  required String location,
}) {
  if (state.booting || state.bootError != null) {
    return location == '/splash' ? null : '/splash';
  }
  if (state.role == null) {
    if (_authRoutes.contains(location)) return null;
    return '/welcome';
  }
  final home = state.role == AppRole.customer ? '/customer' : '/caregiver';
  return location == home ? null : home;
}

/// Builds the app router. The caregiver tree is filled in P3; here its signed-in
/// destination is a placeholder.
GoRouter buildRouter(Ref ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, goState) => authRedirect(
      state: ref.read(authControllerProvider),
      location: goState.uri.path,
    ),
    routes: [
      GoRoute(path: '/splash', builder: (c, s) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (c, s) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (c, s) => const SignupScreen()),
      GoRoute(path: '/customer', builder: (c, s) => const CustomerShell()),
      GoRoute(path: '/caregiver', builder: (c, s) => const RoleHomePlaceholder()),
    ],
  );
}
