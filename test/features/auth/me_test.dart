import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/features/auth/domain/me.dart';

void main() {
  test('parses a customer profile', () {
    final me = Me.fromJson({
      'id': 'u1',
      'phone': '+923001110013',
      'role': 'CUSTOMER',
      'fullName': 'Sara Khan',
      'preferredLanguage': 'en',
      'status': 'ACTIVE',
      'caregiverProfile': null,
    });
    expect(me.id, 'u1');
    expect(me.fullName, 'Sara Khan');
    expect(me.role, 'CUSTOMER');
    expect(me.caregiverProfile, isNull);
  });

  test('parses a caregiver profile with verification status', () {
    final me = Me.fromJson({
      'id': 'c1',
      'phone': '+923001110099',
      'role': 'CAREGIVER',
      'fullName': 'Dr Ali',
      'caregiverProfile': {'id': 'cp1', 'verificationStatus': 'APPROVED'},
    });
    expect(me.role, 'CAREGIVER');
    expect(me.caregiverProfile!.verificationStatus, 'APPROVED');
  });
}
