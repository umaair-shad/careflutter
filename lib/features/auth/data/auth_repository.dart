import '../../../core/session/session_store.dart';
import '../domain/app_role.dart';
import 'auth_api.dart';

/// Bundles the per-role [AuthApi]s (each bound to that role's token-refreshing
/// Dio) and session stores, so the auth controller can pick by role.
class AuthRepository {
  AuthRepository({
    required this.customerApi,
    required this.caregiverApi,
    required this.customerStore,
    required this.caregiverStore,
  });

  final AuthApi customerApi;
  final AuthApi caregiverApi;
  final SessionStore customerStore;
  final SessionStore caregiverStore;

  /// Auth endpoints (OTP, signup, refresh, logout) are role-agnostic; use the
  /// customer-bound client, as the RN app does.
  AuthApi get authApi => customerApi;

  AuthApi apiFor(AppRole role) =>
      role == AppRole.customer ? customerApi : caregiverApi;

  SessionStore storeFor(AppRole role) =>
      role == AppRole.customer ? customerStore : caregiverStore;
}
