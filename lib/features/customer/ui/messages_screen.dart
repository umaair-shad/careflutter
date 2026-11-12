import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../chat/ui/conversations_list.dart';

/// Conversations inbox for the customer. Live chat is wired in P4.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    return AppScreen(
      title: t('p4Chat.title'),
      scroll: false,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: const ConversationsList(),
    );
  }
}
