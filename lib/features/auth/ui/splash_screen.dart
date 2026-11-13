import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/content_width.dart';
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
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: ContentWidth(
                child: Padding(
                  padding: const EdgeInsets.all(Space.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: LogoMark(size: 52)),
                      const SizedBox(height: Space.xl),
                      Container(
                        padding: const EdgeInsets.all(Space.xl),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(Radii.lg + 2),
                          border: Border.all(color: c.border),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: c.brand(50),
                                  borderRadius:
                                      BorderRadius.circular(Radii.md),
                                ),
                                child: Icon(LucideIcons.cloudOff,
                                    size: 20, color: c.brand(700)),
                              ),
                            ),
                            const SizedBox(height: Space.md),
                            AppText(t('p4Auth.splash.offlineTitle'),
                                variant: TypeVariant.lead,
                                weight: AppFontWeight.extrabold,
                                align: TextAlign.center),
                            const SizedBox(height: Space.xs),
                            AppText(t('p4Auth.splash.offlineBody'),
                                variant: TypeVariant.small,
                                color: c.textMuted,
                                align: TextAlign.center),
                            const SizedBox(height: Space.xl),
                            AppButton(
                              label: t('p4Auth.splash.retry'),
                              icon: LucideIcons.refreshCw,
                              block: true,
                              onPressed: () => ref
                                  .read(authControllerProvider.notifier)
                                  .retryBoot(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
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
