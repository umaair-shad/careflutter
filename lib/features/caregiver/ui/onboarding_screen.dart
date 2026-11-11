import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/states.dart';

/// Caregiver registration (P3 - being built).
class CaregiverOnboardingScreen extends ConsumerWidget {
  const CaregiverOnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const AppScreen(
      title: 'Get verified',
      scroll: false,
      child: Center(
        child: EmptyView(
          icon: Icons.build_rounded,
          title: 'Get verified',
          text: 'This screen is coming together.',
        ),
      ),
    );
  }
}
