import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/session/session_providers.dart';
import '../../auth/state/auth_controller.dart';
import '../../customer/domain/pagination.dart';
import '../domain/chat_models.dart';
import 'chat_api.dart';

/// Chat REST client bound to the active role's token-refreshing Dio.
final chatApiProvider =
    Provider<ChatApi>((ref) => ChatApi(ref.watch(activeDioProvider)));

/// The signed-in user's id — used to split messages into mine/theirs.
final currentUserIdProvider = Provider<String?>(
  (ref) => ref.watch(authControllerProvider.select((s) => s.me?.id)),
);

/// GET /chat/conversations — the inbox, most recent first.
final conversationsProvider =
    FutureProvider.autoDispose<List<Conversation>>((ref) async {
  final api = ref.watch(chatApiProvider);
  final convos = await api.listConversations();
  final role = ref.read(authControllerProvider.select((s) => s.me?.role));
  // A customer's counterpart is a caregiver, whose portrait may live on the
  // caregiver profile rather than the mirrored user photo key. Fill it from the
  // public directory so both the inbox and the thread header show the photo.
  if (role != 'CUSTOMER') return convos;
  final missing = convos
      .where((c) =>
          (c.counterpartPhotoUrl ?? '').isEmpty && c.caregiverId.isNotEmpty)
      .toList();
  if (missing.isEmpty) return convos;
  final photos = await Future.wait<List<Object?>>(missing.map((c) async {
    try {
      return [c.counterpartUserId, await api.caregiverPhotoUrl(c.caregiverId)];
    } catch (_) {
      return [c.counterpartUserId, null];
    }
  }));
  final byId = <String, String?>{
    for (final entry in photos)
      entry[0] as String: entry[1] as String?,
  };
  return convos
      .map((c) => (c.counterpartPhotoUrl ?? '').isEmpty
          ? c.withPhoto(byId[c.counterpartUserId])
          : c)
      .toList(growable: false);
});

/// Number of **conversations with unread messages** — the badge on both roles'
/// Messages tab. Deliberately not the sum of `unreadCount`: 60 messages in two
/// conversations must read `2`, not `60`.
final unreadConversationCountProvider = Provider.autoDispose<int>((ref) {
  final convos = ref.watch(conversationsProvider).asData?.value;
  if (convos == null) return 0;
  return convos.where((c) => c.unreadCount > 0).length;
});

/// The single [Conversation] for a counterpart, derived from the inbox list
/// (there is no single-conversation endpoint). Null while loading / unknown.
final conversationProvider =
    Provider.autoDispose.family<Conversation?, String>((ref, counterpartUserId) {
  final convos = ref.watch(conversationsProvider).asData?.value;
  if (convos == null) return null;
  for (final c in convos) {
    if (c.counterpartUserId == counterpartUserId) return c;
  }
  return null;
});

/// GET /chat/conversations/:id/messages — first page (newest-first) for a
/// thread, keyed by counterpartUserId.
final conversationMessagesProvider = FutureProvider.autoDispose
    .family<Paginated<ChatMessage>, String>((ref, counterpartUserId) async {
  return ref
      .watch(chatApiProvider)
      .conversationMessages(counterpartUserId, limit: 50);
});
