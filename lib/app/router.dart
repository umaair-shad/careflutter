import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/i18n/settings_controller.dart' show sharedPreferencesProvider;
import '../features/auth/domain/app_role.dart';
import '../features/auth/state/auth_controller.dart';
import '../features/auth/ui/login_screen.dart';
import '../features/auth/ui/onboarding_screen.dart';
import '../features/auth/ui/signup_screen.dart';
import '../features/auth/ui/splash_screen.dart';
import '../features/customer/domain/address.dart';
import '../features/customer/domain/customer_enums.dart';
import '../features/customer/domain/patient.dart';
import '../features/customer/ui/address_form_screen.dart';
import '../features/customer/ui/addresses_screen.dart';
import '../features/customer/ui/book_screen.dart';
import '../features/customer/ui/booking_detail_screen.dart';
import '../features/customer/ui/caregiver_profile_screen.dart';
import '../features/customer/ui/customer_shell.dart';
import '../features/customer/ui/disputes_screen.dart';
import '../features/customer/ui/edit_profile_screen.dart';
import '../features/customer/ui/emergency_screen.dart';
import '../features/customer/ui/notifications_screen.dart';
import '../features/customer/ui/patient_form_screen.dart';
import '../features/customer/ui/patients_screen.dart';
import '../features/customer/ui/payments_screen.dart';
import '../features/customer/ui/visit_detail_screen.dart';
import '../features/caregiver/ui/caregiver_root.dart';
import '../features/caregiver/ui/cg_notifications_screen.dart';
import '../features/caregiver/ui/cg_profile_screen.dart';
import '../features/caregiver/ui/cg_visit_detail_screen.dart';
import '../features/caregiver/ui/earnings_screen.dart';
import '../features/caregiver/ui/reports_screen.dart';
import '../features/teleconsultation/ui/customer_teleconsult_detail_screen.dart';
import '../features/teleconsultation/ui/customer_teleconsults_screen.dart';
import '../features/teleconsultation/ui/doctor_teleconsult_detail_screen.dart';
import '../features/teleconsultation/ui/doctor_teleconsult_settings_screen.dart';
import '../features/teleconsultation/ui/doctor_teleconsults_screen.dart';
import '../features/chat/ui/chat_thread_screen.dart';
import '../features/legal/ui/about_screen.dart';
import '../features/legal/ui/privacy_screen.dart';
import '../features/legal/ui/terms_screen.dart';
import '../features/settings/ui/notification_prefs_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/support/ui/help_screen.dart';

const _authRoutes = {'/onboarding', '/login', '/signup'};

/// Pure redirect policy (unit-tested). Returns the location to redirect to, or
/// null to stay. Signed out → the Sign-in page; signed in → that role's app.
String? authRedirect({
  required AuthState state,
  required String location,
  bool seenOnboarding = true,
}) {
  if (state.booting || state.bootError != null) {
    return location == '/splash' ? null : '/splash';
  }
  if (state.role == null) {
    if (_authRoutes.contains(location) || location.startsWith('/legal')) {
      return null;
    }
    return seenOnboarding ? '/login' : '/onboarding';
  }
  // Shared signed-in routes (either role).
  if (location.startsWith('/settings') ||
      location == '/help' ||
      location.startsWith('/legal') ||
      location.startsWith('/chat')) {
    return null;
  }
  final home = state.role == AppRole.customer ? '/customer' : '/caregiver';
  // Allow nested detail routes under the role's home (e.g. /customer/book/..).
  if (location == home || location.startsWith('$home/')) return null;
  return home;
}

/// Builds the app router. The caregiver tree is filled in P3; here its signed-in
/// destination is a placeholder.
GoRouter buildRouter(Ref ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => refresh.value++);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, goState) {
      final seenOnboard = ref
              .read(sharedPreferencesProvider)
              .getBool('caresaath.app.seenOnboard') ??
          false;
      return authRedirect(
        state: ref.read(authControllerProvider),
        location: goState.uri.path,
        seenOnboarding: seenOnboard,
      );
    },
    routes: [
      GoRoute(path: '/splash', builder: (c, s) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (c, s) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (c, s) => const SignupScreen()),
      GoRoute(path: '/customer', builder: (c, s) => const CustomerShell()),
      GoRoute(
        path: '/customer/caregiver/:id',
        builder: (c, s) => CaregiverProfileScreen(
          caregiverId: s.pathParameters['id']!,
          onBook: (cg) => c.push('/customer/book/${cg.id}', extra: cg.ratePerVisit),
        ),
      ),
      GoRoute(
        path: '/customer/book/:id',
        builder: (c, s) {
          final extra = s.extra;
          final args = extra is BookRouteArgs
              ? extra
              : BookRouteArgs(ratePerVisit: extra is int ? extra : null);
          return BookScreen(
            caregiverId: s.pathParameters['id']!,
            ratePerVisit: args.ratePerVisit,
            initialImmediate: args.immediate,
            initialAddressId: args.addressId,
            onAddPatient: () => c.push<String>('/customer/patient-form'),
            onAddAddress: () => c.push<String>('/customer/address-form'),
            onBooked: (id) {
              c.go('/customer');
              c.push('/customer/booking/$id');
            },
          );
        },
      ),
      GoRoute(
        path: '/customer/booking/:id',
        builder: (c, s) => BookingDetailScreen(
          bookingId: s.pathParameters['id']!,
          onOpenVisit: (vid) => c.push('/customer/visit/$vid'),
        ),
      ),
      GoRoute(
        path: '/customer/visit/:id',
        builder: (c, s) => VisitDetailScreen(visitId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/customer/patients',
        builder: (c, s) => PatientsScreen(
          onAddPatient: () => c.push('/customer/patient-form'),
          onOpenPatient: (p) => c.push('/customer/patient-form', extra: p),
        ),
      ),
      GoRoute(
        path: '/customer/patient-form',
        builder: (c, s) => PatientFormScreen(
            existing: s.extra as PatientProfile?, onDone: (id) => c.pop(id)),
      ),
      GoRoute(
        path: '/customer/addresses',
        builder: (c, s) => AddressesScreen(
          onAddAddress: () => c.push('/customer/address-form'),
          onOpenAddress: (a) => c.push('/customer/address-form', extra: a),
        ),
      ),
      GoRoute(
        path: '/customer/address-form',
        builder: (c, s) => AddressFormScreen(
            existing: s.extra as Address?, onDone: (id) => c.pop(id)),
      ),
      GoRoute(
          path: '/customer/payments', builder: (c, s) => const PaymentsScreen()),
      GoRoute(
          path: '/customer/teleconsults',
          builder: (c, s) => const CustomerTeleconsultsScreen()),
      GoRoute(
        path: '/customer/teleconsultation/:id',
        builder: (c, s) => CustomerTeleconsultDetailScreen(
          id: s.pathParameters['id']!,
        ),
      ),
      GoRoute(
          path: '/customer/notifications',
          builder: (c, s) => const NotificationsScreen()),
      GoRoute(
        path: '/customer/edit-profile',
        builder: (c, s) => EditProfileScreen(onDone: () => c.pop()),
      ),
      GoRoute(
        path: '/customer/emergency',
        builder: (c, s) {
          final extra = s.extra;
          final args = extra is EmergencyRouteArgs
              ? extra
              : EmergencyRouteArgs(
                  specialty: extra is Specialty ? extra : null);
          return EmergencyScreen(
            initialSpecialty: args.specialty,
            initialAddressId: args.addressId,
            initialUseGps: args.useGps,
            onBook: (nc, addressId) => c.push(
              '/customer/book/${nc.caregiver.id}',
              extra: BookRouteArgs(
                ratePerVisit: nc.caregiver.ratePerVisit,
                immediate: true,
                addressId: addressId,
              ),
            ),
            onAddAddress: () => c.push('/customer/address-form'),
            onAddPatient: () => c.push('/customer/patient-form'),
          );
        },
      ),
      GoRoute(path: '/caregiver', builder: (c, s) => const CaregiverRoot()),
      GoRoute(path: '/caregiver/visits', redirect: (c, s) => '/caregiver'),
      GoRoute(
        path: '/caregiver/visit/:id',
        builder: (c, s) => CgVisitDetailScreen(visitId: s.pathParameters['id']!),
      ),
      GoRoute(
          path: '/caregiver/earnings',
          builder: (c, s) => const EarningsScreen()),
      GoRoute(
        path: '/caregiver/teleconsultations',
        builder: (c, s) => const DoctorTeleconsultsScreen(),
      ),
      GoRoute(
        path: '/caregiver/teleconsultations/settings',
        builder: (c, s) => const DoctorTeleconsultSettingsScreen(),
      ),
      GoRoute(
        path: '/caregiver/teleconsultation/:id',
        builder: (c, s) => DoctorTeleconsultDetailScreen(
          id: s.pathParameters['id']!,
        ),
      ),
      GoRoute(
          path: '/caregiver/profile',
          builder: (c, s) => CgProfileScreen(
                initialEdit: s.uri.queryParameters['edit'] == '1',
              )),
      GoRoute(
          path: '/caregiver/reports', builder: (c, s) => const ReportsScreen()),
      GoRoute(
          path: '/caregiver/notifications',
          builder: (c, s) => const CgNotificationsScreen()),
      GoRoute(
        path: '/chat/thread/:counterpartUserId',
        builder: (c, s) => ChatThreadScreen(
          counterpartUserId: s.pathParameters['counterpartUserId']!,
          counterpartName: s.extra as String?,
        ),
      ),
      GoRoute(path: '/settings', builder: (c, s) => const SettingsScreen()),
      GoRoute(
          path: '/settings/notifications',
          builder: (c, s) => const NotificationPrefsScreen()),
      GoRoute(
          path: '/customer/disputes',
          builder: (c, s) => const DisputesScreen()),
      GoRoute(path: '/help', builder: (c, s) => const HelpScreen()),
      GoRoute(path: '/legal/about', builder: (c, s) => const AboutScreen()),
      GoRoute(path: '/legal/terms', builder: (c, s) => const TermsScreen()),
      GoRoute(
          path: '/legal/privacy', builder: (c, s) => const PrivacyScreen()),
    ],
  );
}
