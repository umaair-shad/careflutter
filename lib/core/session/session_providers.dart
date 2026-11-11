import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
import '../../features/customer/data/customer_providers.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import 'session_store.dart';

/// The two role session stores, created in `main()` and injected here so code
/// outside the auth layer (e.g. the realtime socket) can read the current
/// access token. Overridden in main; the defaults throw if used un-overridden.
final customerSessionStoreProvider = Provider<SessionStore>(
    (_) => throw UnimplementedError('customerSessionStoreProvider not overridden'));
final caregiverSessionStoreProvider = Provider<SessionStore>(
    (_) => throw UnimplementedError('caregiverSessionStoreProvider not overridden'));

/// The store for whichever role is currently signed in, or null when signed out.
final activeSessionStoreProvider = Provider<SessionStore?>((ref) {
  final role = ref.watch(authControllerProvider.select((s) => s.role));
  return switch (role) {
    AppRole.customer => ref.watch(customerSessionStoreProvider),
    AppRole.caregiver => ref.watch(caregiverSessionStoreProvider),
    null => null,
  };
});

/// The token-refreshing Dio for the signed-in role — use this for role-shared
/// endpoints (chat, visit location) that both roles hit on the same paths.
/// Defaults to the customer Dio when signed out (callers should be gated).
final activeDioProvider = Provider<Dio>((ref) {
  final role = ref.watch(authControllerProvider.select((s) => s.role));
  return role == AppRole.caregiver
      ? ref.watch(caregiverDioProvider)
      : ref.watch(customerDioProvider);
});
