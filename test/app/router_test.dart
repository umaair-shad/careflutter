import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/app/router.dart';
import 'package:caresaath/features/auth/domain/app_role.dart';
import 'package:caresaath/features/auth/state/auth_controller.dart';

void main() {
  String? r(AuthState s, {String location = '/'}) =>
      authRedirect(state: s, location: location);

  test('booting redirects to splash', () {
    expect(r(const AuthState(booting: true)), '/splash');
  });

  test('signed out -> welcome (role choice)', () {
    expect(r(const AuthState(booting: false)), '/welcome');
  });

  test('signed out + not seen onboarding -> /onboarding', () {
    expect(
      authRedirect(
        state: const AuthState(booting: false),
        location: '/',
        seenOnboarding: false,
      ),
      '/onboarding',
    );
  });

  test('no redirect when on /onboarding', () {
    expect(
      authRedirect(
        state: const AuthState(booting: false),
        location: '/onboarding',
        seenOnboarding: false,
      ),
      isNull,
    );
  });

  test('customer -> /customer', () {
    expect(r(const AuthState(booting: false, role: AppRole.customer)), '/customer');
  });

  test('caregiver -> /caregiver', () {
    expect(r(const AuthState(booting: false, role: AppRole.caregiver)), '/caregiver');
  });

  test('no redirect when already on an allowed auth route while signed out', () {
    expect(r(const AuthState(booting: false), location: '/login'), isNull);
  });

  test('no redirect when already home', () {
    expect(
      r(const AuthState(booting: false, role: AppRole.customer),
          location: '/customer'),
      isNull,
    );
  });
}
