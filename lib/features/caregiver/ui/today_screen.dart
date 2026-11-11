import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/states.dart';

/// Caregiver home (P3 - being built).
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AppScreen(
      title: 'Today',
      scroll: false,
      child: Center(
        child: EmptyView(
          icon: Icons.build_rounded,
          title: 'Today',
          text: 'This screen is coming together.',
        ),
      ),
    );
  }
}
