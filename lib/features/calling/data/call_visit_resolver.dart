import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/session/session_providers.dart';
import '../../auth/domain/app_role.dart';
import '../../auth/state/auth_controller.dart';

/// The visit statuses the call gateway refuses to route (`CLOSED_VISIT_STATUSES`
/// in `backend/src/realtime/call-signaling.service.ts`). A visit in any other
/// status can carry a call.
const _closedVisitStatuses = {'COMPLETED', 'CANCELLED', 'DECLINED'};

/// Resolves the real `Visit.id` needed by `call:invite` from a chat booking id.
///
/// Chat conversations are booking-scoped and deliberately do not carry a visit
/// id; the signaling gateway, on the other hand, authorizes against a visit.
/// This resolver reads the booking from the live API for the signed-in role and
/// picks one of its still-open visits. It never synthesizes an identifier — when
/// no open visit exists it returns null and the caller shows a localized
/// fallback message.
class CallVisitResolver {
  CallVisitResolver(this._dio, this._role);

  final Dio _dio;
  final AppRole? _role;

  Future<String?> openVisitIdForBooking(String bookingId) async {
    if (bookingId.isEmpty) return null;
    try {
      final List<dynamic>? visits = switch (_role) {
        AppRole.customer => await _customerVisits(bookingId),
        AppRole.caregiver => await _caregiverVisits(bookingId),
        null => null,
      };
      return _pickOpenVisitId(visits);
    } on DioException catch (_) {
      // A missing/forbidden booking or a network blip simply means "not
      // callable right now"; the UI owns the explanatory copy.
      return null;
    }
  }

  /// GET /customer/bookings/:id → `{ ..., visits: [...] }`.
  Future<List<dynamic>?> _customerVisits(String bookingId) async {
    final res = await _dio.get<Map<String, dynamic>>(
        '/customer/bookings/$bookingId');
    final visits = res.data?['visits'];
    return visits is List ? visits : null;
  }

  /// The caregiver API has no single-booking detail route, but its booking list
  /// includes each booking's visits. Filter the live page by the id we already
  /// have; never guess a visit id when it isn't in the response.
  Future<List<dynamic>?> _caregiverVisits(String bookingId) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/caregiver/bookings',
      queryParameters: const <String, dynamic>{'group': 'all', 'limit': 100},
    );
    final items = res.data?['items'];
    if (items is! List) return null;
    for (final item in items) {
      if (item is! Map) continue;
      if (item['id']?.toString() != bookingId) continue;
      final visits = item['visits'];
      return visits is List ? visits : null;
    }
    return null;
  }

  /// Prefer an in-progress visit, then the earliest scheduled one. Only the
  /// id from the payload is returned.
  String? _pickOpenVisitId(List<dynamic>? visits) {
    if (visits == null) return null;
    final open = visits.whereType<Map>().where((v) {
      final status = v['status']?.toString();
      return status != null && !_closedVisitStatuses.contains(status);
    }).toList();
    if (open.isEmpty) return null;

    final rank = <String, int>{
      'IN_PROGRESS': 0,
      'CHECKED_IN': 1,
      'EN_ROUTE': 2,
      'CONFIRMED': 3,
      'REQUESTED': 4,
    };
    open.sort((a, b) {
      final byStage = (rank[a['status']?.toString()] ?? 9)
          .compareTo(rank[b['status']?.toString()] ?? 9);
      if (byStage != 0) return byStage;
      return (a['scheduledDate']?.toString() ?? '')
          .compareTo(b['scheduledDate']?.toString() ?? '');
    });
    final id = open.first['id']?.toString();
    return (id == null || id.isEmpty) ? null : id;
  }
}

/// Bound to the active role's token-refreshing Dio.
final callVisitResolverProvider = Provider<CallVisitResolver>((ref) {
  return CallVisitResolver(
    ref.watch(activeDioProvider),
    ref.watch(authControllerProvider.select((s) => s.role)),
  );
});
