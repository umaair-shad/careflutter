import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/states.dart';

/// Caregiver menu (P3 - being built).
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AppScreen(
      title: 'More',
      scroll: false,
      child: Center(
        child: EmptyView(
          icon: Icons.build_rounded,
          title: 'More',
          text: 'This screen is coming together.',
        ),
      ),
    );
  }
}
