import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/logo.dart';
import '../../auth/state/auth_controller.dart';

/// Shown to a caregiver whose profile is submitted but not yet approved (FR-CG2).
class CaregiverStatusScreen extends ConsumerStatefulWidget {
  const CaregiverStatusScreen({super.key});

  @override
  ConsumerState<CaregiverStatusScreen> createState() => _State();
}

class _State extends ConsumerState<CaregiverStatusScreen> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await ref.read(authControllerProvider.notifier).reloadMe();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () =>
                      ref.read(authControllerProvider.notifier).signOut(),
                  icon: Icon(LucideIcons.logOut, size: 18, color: c.textMuted),
                  label: AppText(t('p4CaregiverB.status.signOut'),
                      color: c.textMuted),
                ),
              ),
              const Spacer(),
              Container(
                width: 92,
                height: 92,
                decoration:
                    BoxDecoration(color: c.accent(50), shape: BoxShape.circle),
                child: Icon(LucideIcons.hourglass,
                    color: c.accent(600), size: 44),
              ),
              const SizedBox(height: Space.xl),
              AppText(t('p4CaregiverB.status.underReview'),
                  variant: TypeVariant.h1,
                  weight: AppFontWeight.extrabold,
                  align: TextAlign.center),
              const SizedBox(height: Space.md),
              AppText(
                t('p4CaregiverB.status.underReviewBody'),
                color: c.textMuted,
                align: TextAlign.center,
              ),
              const Spacer(),
              AppButton(
                label: t('p4CaregiverB.status.checkStatus'),
                icon: LucideIcons.refreshCw,
                block: true,
                loading: _checking,
                onPressed: _check,
              ),
              const SizedBox(height: Space.sm),
              const LogoMark(size: 28, variant: LogoVariant.onLight),
            ],
          ),
        ),
      ),
    );
  }
}
