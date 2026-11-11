import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_screen.dart';
import '../../shared/widgets/app_text.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import '../auth/state/auth_controller.dart';

/// Temporary landing after sign-in, until P2/P3 build the real role apps.
class RoleHomePlaceholder extends ConsumerWidget {
  const RoleHomePlaceholder({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authControllerProvider);
    final role = state.role?.name ?? 'unknown';
    return AppScreen(
      title: 'CareSaath',
      scroll: false,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppText('Signed in as $role',
                variant: TypeVariant.h2, weight: AppFontWeight.bold),
            if (state.me != null) ...[
              const SizedBox(height: Space.sm),
              AppText(state.me!.fullName, color: context.care.textMuted),
            ],
            const SizedBox(height: Space.xxl),
            AppButton(
              label: 'Sign out',
              variant: ButtonVariant.dangerOutline,
              onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            ),
          ],
        ),
      ),
    );
  }
}
