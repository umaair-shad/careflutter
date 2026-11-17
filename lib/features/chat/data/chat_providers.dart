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
  return ref.watch(chatApiProvider).listConversations();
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
