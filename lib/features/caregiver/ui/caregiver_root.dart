import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/widgets/logo.dart';
import '../../auth/domain/caregiver_stage.dart';
import '../../auth/state/auth_controller.dart';
import 'caregiver_shell.dart';
import 'onboarding_screen.dart';
import 'status_screen.dart';

/// Gates the caregiver app on verification (FR-CG2): no unverified caregiver
/// reaches the working tabs.
///  - onboarding → registration form
///  - pending    → "under review" status
///  - approved   → the shell
class CaregiverRoot extends ConsumerWidget {
  const CaregiverRoot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(authControllerProvider.select((s) => s.caregiverStage));
    switch (stage) {
      case CaregiverStage.approved:
        return const CaregiverShell();
      case CaregiverStage.pending:
        return const CaregiverStatusScreen();
      case CaregiverStage.onboarding:
        return const CaregiverOnboardingScreen();
      case null:
        return const Scaffold(body: BrandLoader());
    }
  }
}
