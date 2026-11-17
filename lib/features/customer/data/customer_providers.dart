import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/address.dart';
import '../domain/booking.dart';
import '../domain/customer_enums.dart';
import '../domain/dispute.dart';
import '../domain/emergency_contact.dart';
import '../domain/patient.dart';
import 'customer_api.dart';

/// Selected bottom-nav tab in the customer shell (0=Home…4=Account), so any
/// screen can switch tabs (e.g. Home's search shortcut → Find Care).
class CustomerTab extends Notifier<int> {
  @override
  int build() => 0;
  void select(int index) => state = index;
}

final customerTabProvider = NotifierProvider<CustomerTab, int>(CustomerTab.new);

/// Selected specialty filter for Find Care screen (e.g. when navigated from Home service grid).
class CustomerSpecialtyFilter extends Notifier<Specialty?> {
  @override
  Specialty? build() => null;
  void select(Specialty? specialty) => state = specialty;
}

final customerSpecialtyFilterProvider =
    NotifierProvider<CustomerSpecialtyFilter, Specialty?>(CustomerSpecialtyFilter.new);

/// The customer-bound token-refreshing Dio (overridden in `main`).
final customerDioProvider = Provider<Dio>(
  (ref) => throw UnimplementedError('override customerDioProvider'),
);

final customerApiProvider =
    Provider<CustomerApi>((ref) => CustomerApi(ref.read(customerDioProvider)));

/// All of the customer's bookings (most recent first), used by Home + Bookings.
final customerBookingsProvider =
    FutureProvider.autoDispose<List<CustomerBookingListItem>>((ref) async {
  final res = await ref.watch(customerApiProvider).listBookings(limit: 50);
  return res.items;
});

/// Active (REQUESTED / CONFIRMED) bookings — the Bookings tab badge. Derived
/// from the list Home + Bookings already load, so it costs no extra request.
final customerActiveBookingsCountProvider = Provider.autoDispose<int>((ref) {
  final bookings = ref.watch(customerBookingsProvider).asData?.value;
  if (bookings == null) return 0;
  return bookings
      .where((b) =>
          b.booking.status == BookingStatus.requested.wire ||
          b.booking.status == BookingStatus.confirmed.wire)
      .length;
});

/// The customer's patient profiles.
final customerPatientsProvider =
    FutureProvider.autoDispose<List<PatientProfile>>((ref) async {
  return ref.watch(customerApiProvider).listPatients();
});

/// The customer's saved addresses.
final customerAddressesProvider =
    FutureProvider.autoDispose<List<Address>>((ref) async {
  return ref.watch(customerApiProvider).listAddresses();
});

/// The customer's SOS emergency contacts (most recent first).
final customerEmergencyContactsProvider =
    FutureProvider.autoDispose<List<EmergencyContact>>((ref) async {
  return ref.watch(customerApiProvider).listEmergencyContacts();
});

/// The customer's disputes (most recent first), used by the Disputes screen.
final customerDisputesProvider =
    FutureProvider.autoDispose<List<DisputeRow>>((ref) async {
  return ref.watch(customerApiProvider).listDisputes();
});

/// Unread PUSH notification count for the bell badge.
final customerUnreadCountProvider =
    FutureProvider.autoDispose<int>((ref) async {
  final res =
      await ref.watch(customerApiProvider).listNotifications(limit: 50);
  return res.items.where((n) => !n.isRead).length;
});
