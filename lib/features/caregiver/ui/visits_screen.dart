import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/states.dart';

/// Scheduled visits (P3 - being built).
class VisitsScreen extends ConsumerWidget {
  const VisitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AppScreen(
      title: 'Visits',
      scroll: false,
      child: Center(
        child: EmptyView(
          icon: Icons.build_rounded,
          title: 'Visits',
          text: 'This screen is coming together.',
        ),
      ),
    );
  }
}
