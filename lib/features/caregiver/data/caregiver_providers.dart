import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/availability.dart';
import '../domain/care_request.dart';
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

/// Upcoming/in-progress visits — the Visits tab badge. One lightweight page;
/// completed/cancelled visits don't need a call-to-action badge.
final caregiverUpcomingVisitsCountProvider =
    FutureProvider.autoDispose<int>((ref) async {
  final res = await ref.watch(caregiverApiProvider).listVisits(limit: 50);
  const active = {
    VisitStatus.confirmed,
    VisitStatus.enRoute,
    VisitStatus.checkedIn,
    VisitStatus.inProgress,
  };
  return res.items.where((v) => active.contains(v.visit.status)).length;
});

/// GET /care-requests/radar — live care requests & current online radar fix.
final caregiverRadarProvider =
    FutureProvider.autoDispose<CaregiverRadarResponse>((ref) async {
  return ref.watch(caregiverApiProvider).getRadar();
});

/// Whether the caregiver has a live visit in progress (`EN_ROUTE`, `CHECKED_IN`,
/// `IN_PROGRESS`, `CHECKED_OUT`), locking offline toggle until completion.
final caregiverHasLiveVisitProvider =
    FutureProvider.autoDispose<bool>((ref) async {
  final res = await ref.watch(caregiverApiProvider).listVisits(limit: 50);
  const liveStatuses = {
    VisitStatus.enRoute,
    VisitStatus.checkedIn,
    VisitStatus.inProgress,
    VisitStatus.checkedOut,
  };
  return res.items.any((v) => liveStatuses.contains(v.visit.status));
});

/// GET /caregiver/profile `acceptingImmediate` / `availableNow` state.
final caregiverAvailableNowProvider =
    FutureProvider.autoDispose<AvailableNowStatus>((ref) async {
  final p = await ref.watch(caregiverApiProvider).getProfile();
  return AvailableNowStatus(
    acceptingImmediate: p.acceptingImmediate,
    availableNow: p.availableNow,
    locationUpdatedAt: null,
  );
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
