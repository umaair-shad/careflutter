import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/states.dart';

/// Conversations (P3 - being built).
class CgMessagesScreen extends ConsumerWidget {
  const CgMessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AppScreen(
      title: 'Messages',
      scroll: false,
      child: Center(
        child: EmptyView(
          icon: LucideIcons.wrench,
          title: 'Messages',
          text: 'This screen is coming together.',
        ),
      ),
    );
  }
}
