import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/state/auth_controller.dart';
import '../../features/caregiver/data/caregiver_providers.dart';
import '../../features/caregiver/ui/cg_notifications_screen.dart';
import '../../features/caregiver/ui/cg_profile_screen.dart' as cgprofile;
import '../../features/caregiver/ui/cg_visit_detail_screen.dart' as cgvisit;
import '../../features/caregiver/ui/earnings_screen.dart';
import '../../features/caregiver/ui/more_screen.dart';
import '../../features/caregiver/ui/reports_screen.dart';
import '../../features/caregiver/ui/requests_screen.dart' as cgreq;
import '../../features/caregiver/ui/status_screen.dart';
import '../../features/caregiver/ui/today_screen.dart' as cgtoday;
import '../../features/caregiver/ui/visits_screen.dart';
import '../../features/chat/data/chat_providers.dart';
import '../../features/customer/data/customer_providers.dart';
import '../../features/customer/ui/booking_detail_screen.dart' as cubooking;
import '../../features/customer/ui/caregiver_profile_screen.dart' as cuprofile;
import '../../features/customer/ui/find_care_screen.dart' as cupublic;
import '../../features/customer/ui/notifications_screen.dart' as cunotif;
import '../../features/customer/ui/payments_screen.dart';
import '../../features/customer/ui/visit_detail_screen.dart' as cuvisit;
import 'realtime_service.dart';

/// One global bridge between backend realtime events and every cached view.
///
/// Without this, a booking created on the web reaches the caregiver's socket but
/// the already-mounted Requests/Today providers keep showing stale data until a
/// manual refresh — and the bottom-nav count stays at zero. Screen-level
/// listeners are not enough: the user may be on another tab when it arrives.
/// A resume observer is registered here too, as a safety net for missed events.
final _realtimeBridgeProvider = Provider<bool>((ref) {
  final sub = ref.read(realtimeServiceProvider).events.listen((event) {
    _apply(ref, event);
  });
  final observer = _ResumeSyncObserver(ref);
  WidgetsBinding.instance.addObserver(observer);
  ref.onDispose(() {
    sub.cancel();
    WidgetsBinding.instance.removeObserver(observer);
  });
  return true;
});

/// Call once from the root widget's build, next to [wireRealtimeLifecycle].
void wireRealtimeInvalidation(WidgetRef ref) {
  ref.watch(_realtimeBridgeProvider);
}

/// Small handle so widgets (e.g. the FCM listener) can trigger the same full
/// refresh from a [WidgetRef] without duplicating the invalidation map.
final dataRefreshProvider = Provider<DataRefresh>((ref) => DataRefresh(ref));

class DataRefresh {
  DataRefresh(this._ref);
  final Ref _ref;
  void all() => invalidateAllDataCaches(_ref);
}

/// Refresh everything after a reconnect / foreground resume / foreground push.
/// Exported so the push layer can reuse the exact same map.
void invalidateAllDataCaches(Ref ref) {
  _invalidateProfileCaches(ref);
  _invalidateBookings(ref);
  _invalidateVisits(ref);
  _invalidateChat(ref);
  _invalidatePayments(ref);
  _invalidateNotifications(ref);
  ref.invalidate(customerDisputesProvider);
  ref.invalidate(caregiverSafetyReportsProvider);
  ref.invalidate(caregiverReportableVisitsProvider);
}

class _ResumeSyncObserver extends WidgetsBindingObserver {
  _ResumeSyncObserver(this._ref);
  final Ref _ref;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    invalidateAllDataCaches(_ref);
  }
}

void _apply(Ref ref, RealtimeEvent event) {
  final data = event.data;
  if (event.event == 'ready' || event.event == 'connect') {
    // Socket (re)authenticated — events emitted while offline were lost.
    invalidateAllDataCaches(ref);
    return;
  }
  if (event.event == 'entity.updated' && data is Map) {
    switch (data['type']) {
      case 'booking':
        _invalidateBookings(ref);
      case 'visit':
        _invalidateVisits(ref);
        _invalidateBookings(ref);
      case 'payment':
      case 'payout':
        _invalidatePayments(ref);
        _invalidateVisits(ref);
      case 'chat_message':
        // New message, edit, soft-delete or read receipt — refresh both the
        // open thread and the inbox list/unread badge.
        _invalidateChat(ref);
      case 'caregiver':
      case 'user':
      case 'verification':
        // Profile/photo/name/availability changed on web or the other app.
        _invalidateProfileCaches(ref);
      case 'dispute':
      case 'incident':
        ref.invalidate(customerDisputesProvider);
        ref.invalidate(caregiverSafetyReportsProvider);
        ref.invalidate(caregiverReportableVisitsProvider);
      case 'review':
        ref.invalidate(cgprofile.caregiverProfileProvider);
        ref.invalidate(cuprofile.caregiverProfileProvider);
    }
    return;
  }

  if (event.event == 'notification.created' ||
      event.event == 'notification.read') {
    _invalidateNotifications(ref);
    return;
  }

  if (event.event == 'message.reaction') {
    _invalidateChat(ref);
    return;
  }

  if (event.event == 'care_request.new' ||
      event.event == 'care_request.updated' ||
      event.event == 'care_request.closed' ||
      event.event == 'care_request.won' ||
      event.event == 'care_offer.received' ||
      event.event == 'care_offer.declined') {
    ref.invalidate(caregiverRadarProvider);
    ref.invalidate(caregiverPendingRequestsCountProvider);
    _invalidateBookings(ref);
    _invalidateNotifications(ref);
  }
}

void _invalidateProfileCaches(Ref ref) {
  ref.read(authControllerProvider.notifier).reloadMe().catchError((_) {});
  ref.invalidate(cgprofile.caregiverProfileProvider);
  ref.invalidate(cgStatusProfileProvider);
  ref.invalidate(cgShareStatusProvider);
  ref.invalidate(caregiverAvailableNowProvider);
  ref.invalidate(caregiverRadarProvider);
  ref.invalidate(caregiverSafetyReportsProvider);
  ref.invalidate(caregiverReportableVisitsProvider);
  ref.invalidate(cuprofile.caregiverProfileProvider);
  ref.invalidate(cupublic.caregiverSearchProvider);
  ref.invalidate(conversationsProvider);
}

void _invalidateBookings(Ref ref) {
  // Caregiver side — the reported case: web creates a booking, Dr Ahmed's
  // Requests tab and the bottom-nav count must show it without a reload.
  ref.invalidate(cgreq.caregiverPendingRequestsProvider);
  ref.invalidate(caregiverPendingRequestsCountProvider);
  ref.invalidate(caregiverUpcomingVisitsCountProvider);
  ref.invalidate(cgtoday.caregiverTodayProvider);
  ref.invalidate(caregiverVisitsProvider);
  // Customer side.
  ref.invalidate(customerBookingsProvider);
  ref.invalidate(customerActiveBookingsCountProvider);
  ref.invalidate(cubooking.bookingDetailProvider);
}

void _invalidateVisits(Ref ref) {
  ref.invalidate(caregiverVisitsProvider);
  ref.invalidate(cgtoday.caregiverTodayProvider);
  ref.invalidate(caregiverUpcomingVisitsCountProvider);
  ref.invalidate(cgvisit.cgVisitDetailProvider);
  ref.invalidate(cgvisit.cgVisitMedicalOrdersProvider);
  ref.invalidate(cuvisit.visitDetailProvider);
  ref.invalidate(cuvisit.visitMedicalOrdersProvider);
}

void _invalidateChat(Ref ref) {
  ref.invalidate(conversationsProvider);
  ref.invalidate(conversationProvider);
  ref.invalidate(conversationMessagesProvider);
  ref.invalidate(unreadConversationCountProvider);
}

void _invalidatePayments(Ref ref) {
  ref.invalidate(customerPaymentsProvider);
  ref.invalidate(caregiverEarningsProvider);
  ref.invalidate(caregiverPayoutAccountsProvider);
  ref.invalidate(caregiverPayoutsProvider);
}

void _invalidateNotifications(Ref ref) {
  ref.invalidate(caregiverNotificationsProvider);
  ref.invalidate(caregiverUnreadNotificationsProvider);
  ref.invalidate(cunotif.customerNotificationsProvider);
  ref.invalidate(customerUnreadCountProvider);
}
