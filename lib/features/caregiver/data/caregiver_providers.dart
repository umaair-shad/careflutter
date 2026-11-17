import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../chat/data/chat_providers.dart';
import '../domain/enums.dart';
import 'caregiver_api.dart';

/// Selected bottom-nav tab in the caregiver shell (0=Today…4=More).
class CaregiverTab extends Notifier<int> {
  @override
  int build() => 0;
  void select(int index) => state = index;
}

final caregiverTabProvider =
    NotifierProvider<CaregiverTab, int>(CaregiverTab.new);

/// The caregiver-bound token-refreshing Dio (overridden in `main`).
final caregiverDioProvider = Provider<Dio>(
  (ref) => throw UnimplementedError('override caregiverDioProvider'),
);

final caregiverApiProvider =
    Provider<CaregiverApi>((ref) => CaregiverApi(ref.read(caregiverDioProvider)));

/// Count of pending (REQUESTED) bookings — the badge on the Requests tab. Uses
/// the paginated total so it never pulls more than one row.
final caregiverPendingRequestsCountProvider =
    FutureProvider.autoDispose<int>((ref) async {
  final res = await ref.watch(caregiverApiProvider).listBookings(
        status: CaregiverBookingStatus.requested,
        limit: 1,
      );
  return res.total;
});

/// Total unread chat messages — the badge on the Messages tab. Derived from the
/// role-shared conversations inbox.
final caregiverUnreadMessagesCountProvider = Provider.autoDispose<int>((ref) {
  final convos = ref.watch(conversationsProvider).asData?.value;
  if (convos == null) return 0;
  return convos.fold<int>(0, (sum, c) => sum + c.unreadCount);
});

/// Unread in-app notifications — the badge in the shared home header. Uses the
/// paginated `total`, so it never pulls more than one row.
final caregiverUnreadNotificationsProvider =
    FutureProvider.autoDispose<int>((ref) async {
  final res = await ref.watch(caregiverApiProvider).notifications(
        unread: true,
        limit: 1,
      );
  return res.total;
});
