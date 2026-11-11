import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../chat/ui/conversations_list.dart';

/// Conversations inbox for the customer. Live chat is wired in P4.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AppScreen(
      title: 'Messages',
      scroll: false,
      padding: EdgeInsets.symmetric(horizontal: 12),
      child: ConversationsList(),
    );
  }
}
