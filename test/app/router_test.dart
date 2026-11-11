import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/app/router.dart';
import 'package:caresaath/features/auth/domain/app_role.dart';
import 'package:caresaath/features/auth/state/auth_controller.dart';

void main() {
  String? r(AuthState s, {bool introSeen = true, String location = '/'}) =>
      authRedirect(state: s, introSeen: introSeen, location: location);

  test('booting redirects to splash', () {
    expect(r(const AuthState(booting: true)), '/splash');
  });

  test('signed out, intro not seen -> intro', () {
    expect(r(const AuthState(booting: false), introSeen: false), '/intro');
  });

  test('signed out, intro seen -> welcome', () {
    expect(r(const AuthState(booting: false), introSeen: true), '/welcome');
  });

  test('customer -> /customer', () {
    expect(r(const AuthState(booting: false, role: AppRole.customer)), '/customer');
  });

  test('caregiver -> /caregiver', () {
    expect(r(const AuthState(booting: false, role: AppRole.caregiver)), '/caregiver');
  });

  test('no redirect when already on an allowed auth route while signed out', () {
    expect(
      r(const AuthState(booting: false), location: '/login'),
      isNull,
    );
  });

  test('no redirect when already home', () {
    expect(
      r(const AuthState(booting: false, role: AppRole.customer),
          location: '/customer'),
      isNull,
    );
  });
}
