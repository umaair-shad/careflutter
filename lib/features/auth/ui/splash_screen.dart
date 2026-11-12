import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/logo.dart';
import '../state/auth_controller.dart';

/// Branded splash while the session hydrates. If the boot /me call failed on a
/// network/5xx (session kept), show a retry instead of dropping to login.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final bootError = ref.watch(authControllerProvider.select((s) => s.bootError));

    if (bootError != null) {
      return Scaffold(
        backgroundColor: c.bg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const LogoMark(size: 56),
                const SizedBox(height: Space.xl),
                AppText(t('p4Auth.splash.offlineTitle'),
                    variant: TypeVariant.lead, weight: AppFontWeight.bold),
                const SizedBox(height: Space.xs),
                AppText(t('p4Auth.splash.offlineBody'),
                    color: c.textMuted, align: TextAlign.center),
                const SizedBox(height: Space.xl),
                AppButton(
                  label: t('p4Auth.splash.retry'),
                  onPressed: () => ref.read(authControllerProvider.notifier).retryBoot(),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.bg,
      body: const BrandLoader(),
    );
  }
}
