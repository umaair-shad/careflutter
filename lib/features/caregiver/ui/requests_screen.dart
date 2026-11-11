import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/states.dart';

/// Incoming booking requests (P3 - being built).
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AppScreen(
      title: 'Requests',
      scroll: false,
      child: Center(
        child: EmptyView(
          icon: Icons.build_rounded,
          title: 'Requests',
          text: 'This screen is coming together.',
        ),
      ),
    );
  }
}
