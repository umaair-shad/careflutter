import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/features/customer/data/customer_providers.dart';
import 'package:caresaath/features/customer/domain/customer_enums.dart';

void main() {
  group('Customer Navigation & Specialty Filter Providers', () {
    test('customerTabProvider defaults to 0 (Home) and can select any tab', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(customerTabProvider), 0);

      container.read(customerTabProvider.notifier).select(1);
      expect(container.read(customerTabProvider), 1); // Find Care tab

      container.read(customerTabProvider.notifier).select(2);
      expect(container.read(customerTabProvider), 2); // Bookings tab

      container.read(customerTabProvider.notifier).select(3);
      expect(container.read(customerTabProvider), 3); // Messages tab

      container.read(customerTabProvider.notifier).select(4);
      expect(container.read(customerTabProvider), 4); // Account tab
    });

    test('customerSpecialtyFilterProvider starts null and updates on service selection', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(customerSpecialtyFilterProvider), isNull);

      // Select doctor specialty
      container.read(customerSpecialtyFilterProvider.notifier).select(Specialty.doctor);
      expect(container.read(customerSpecialtyFilterProvider), Specialty.doctor);

      // Select nursing
      container.read(customerSpecialtyFilterProvider.notifier).select(Specialty.nursing);
      expect(container.read(customerSpecialtyFilterProvider), Specialty.nursing);

      // Select physiotherapy
      container.read(customerSpecialtyFilterProvider.notifier).select(Specialty.physiotherapy);
      expect(container.read(customerSpecialtyFilterProvider), Specialty.physiotherapy);

      // Select elderly care
      container.read(customerSpecialtyFilterProvider.notifier).select(Specialty.elderlyCare);
      expect(container.read(customerSpecialtyFilterProvider), Specialty.elderlyCare);

      // Clear back to All (null)
      container.read(customerSpecialtyFilterProvider.notifier).select(null);
      expect(container.read(customerSpecialtyFilterProvider), isNull);
    });

    test('Specialty.from maps wire strings correctly including DOCTOR', () {
      expect(Specialty.from('NURSING'), Specialty.nursing);
      expect(Specialty.from('PHYSIOTHERAPY'), Specialty.physiotherapy);
      expect(Specialty.from('POST_SURGERY_CARE'), Specialty.postSurgeryCare);
      expect(Specialty.from('ELDERLY_CARE'), Specialty.elderlyCare);
      expect(Specialty.from('DOCTOR'), Specialty.doctor);
      expect(Specialty.from('UNKNOWN'), isNull);
    });

    test('Simulating service tap sets specialty filter and switches to Find Care tab', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // User on HomeScreen taps "Doctor" in service grid:
      const tappedWire = 'DOCTOR';
      final specialty = Specialty.from(tappedWire);
      container.read(customerSpecialtyFilterProvider.notifier).select(specialty);
      container.read(customerTabProvider.notifier).select(1);

      expect(container.read(customerTabProvider), 1);
      expect(container.read(customerSpecialtyFilterProvider), Specialty.doctor);
    });

    test('Simulating post-booking sets tab to Bookings (2)', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // User creates booking on BookScreen:
      container.read(customerTabProvider.notifier).select(2);
      expect(container.read(customerTabProvider), 2);
    });
  });
}
