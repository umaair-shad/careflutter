import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/domain/app_role.dart';
import '../../features/auth/state/auth_controller.dart';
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
