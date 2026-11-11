import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/states.dart';

/// Conversations list. Live chat transport is wired in P4; this is the shell.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AppScreen(
      title: 'Messages',
      scroll: false,
      child: Center(
        child: EmptyView(
          icon: LucideIcons.messageSquare,
          title: 'No conversations yet',
          text: 'Chat with your caregiver opens here once a visit is booked.',
        ),
      ),
    );
  }
}
