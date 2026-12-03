import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/permissions/permission_setup.dart';
import '../../../core/security/app_lock_controller.dart';
import '../../../core/session/session_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/segmented.dart';

/// App settings: appearance, language and text size. The three preferences sit
/// in one bordered group, each a settings row (mint icon chip, label, helper)
/// over its [Segmented] control, bound to the [settingsProvider].
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final t = ref.watch(translateProvider);
    final lockState = ref.watch(appLockProvider);

    return AppScreen(
      title: t('p4Misc.settings.title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Entrance(
            child: Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.card),
                side: BorderSide(color: c.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () =>
                    ref.read(permissionSetupVisibleProvider.notifier).show(),
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.brand(50),
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Icon(
                          LucideIcons.shieldCheck,
                          size: 20,
                          color: c.brand(700),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppText(
                              t('common.permissionSetup.settingsRowTitle'),
                              variant: TypeVariant.body,
                              weight: AppFontWeight.bold,
                              maxLines: 1,
                            ),
                            const SizedBox(height: 1),
                            AppText(
                              t('common.permissionSetup.settingsRowHelper'),
                              variant: TypeVariant.small,
                              color: c.textMuted,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: c.textSubtle,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          Entrance(
            child: Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.card),
                side: BorderSide(color: c.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: lockState.isAuthenticating
                    ? null
                    : () async {
                        final nextVal = !lockState.isEnabled;
                        final reason = nextVal
                            ? t('common.appLock.enableReason')
                            : t('common.appLock.disableReason');
                        await ref
                            .read(appLockProvider.notifier)
                            .setEnabled(nextVal, localizedReason: reason);
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.lg,
                    vertical: Space.md,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.brand(50),
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Icon(
                          lockState.hasFace
                              ? LucideIcons.scanFace
                              : LucideIcons.fingerprint,
                          size: 20,
                          color: c.brand(700),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppText(
                              t('common.appLock.settingsTitle'),
                              variant: TypeVariant.body,
                              weight: AppFontWeight.bold,
                              maxLines: 1,
                            ),
                            const SizedBox(height: 1),
                            AppText(
                              t('common.appLock.settingsHelper'),
                              variant: TypeVariant.small,
                              color: c.textMuted,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Switch.adaptive(
                        value: lockState.isEnabled,
                        activeTrackColor: c.brand(600),
                        onChanged: lockState.isAuthenticating
                            ? null
                            : (val) async {
                                final reason = val
                                    ? t('common.appLock.enableReason')
                                    : t('common.appLock.disableReason');
                                await ref
                                    .read(appLockProvider.notifier)
                                    .setEnabled(val, localizedReason: reason);
                              },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.lg),
          Entrance(
            child: Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PrefRow(
                    icon: LucideIcons.sunMoon,
                    label: t('p4Misc.settings.appearance'),
                    helper: t('p4Misc.settings.appearanceHelper'),
                    control: Segmented<ThemePref>(
                      value: settings.themePref,
                      onChanged: controller.setThemePref,
                      options: [
                        SegmentOption(
                            ThemePref.system, t('p4Misc.settings.system')),
                        SegmentOption(
                            ThemePref.light, t('p4Misc.settings.light')),
                        SegmentOption(
                            ThemePref.dark, t('p4Misc.settings.dark')),
                      ],
                    ),
                  ),
                  const _RowDivider(),
                  _PrefRow(
                    icon: LucideIcons.languages,
                    label: t('p4Misc.settings.language'),
                    helper: t('p4Misc.settings.languageHelper'),
                    control: Segmented<AppLocale>(
                      value: settings.locale,
                      onChanged: (next) async {
                        await controller.setLocale(next);
                        try {
                          if (ref.read(activeSessionStoreProvider)?.get() !=
                              null) {
                            await ref.read(activeDioProvider).patch(
                              '/customer/me',
                              data: {
                                'preferredLanguage':
                                    next == AppLocale.ur ? 'UR' : 'EN',
                              },
                            );
                          }
                        } catch (_) {}
                      },
                      options: [
                        SegmentOption(
                            AppLocale.en, t('p4Misc.settings.english')),
                        const SegmentOption(AppLocale.ur, 'اردو'),
                      ],
                    ),
                  ),
                  const _RowDivider(),
                  _PrefRow(
                    icon: LucideIcons.aLargeSmall,
                    label: t('p4Misc.settings.textSize'),
                    helper: t('p4Misc.settings.textSizeHelper'),
                    control: Segmented<TextSize>(
                      value: settings.textSize,
                      onChanged: controller.setTextSize,
                      options: [
                        SegmentOption(
                            TextSize.small, t('p4Misc.settings.small')),
                        SegmentOption(
                            TextSize.medium, t('p4Misc.settings.medium')),
                        SegmentOption(
                            TextSize.large, t('p4Misc.settings.large')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The hairline that splits two settings rows.
class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Divider(
      height: 1,
      thickness: 1,
      color: c.border,
      indent: Space.md,
      endIndent: Space.md,
    );
  }
}

/// One settings row: a mint icon chip with the preference's label and helper,
/// and the control beneath it.
class _PrefRow extends StatelessWidget {
  const _PrefRow({
    required this.icon,
    required this.label,
    required this.helper,
    required this.control,
  });

  final IconData icon;
  final String label;
  final String helper;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Icon(icon, size: 20, color: c.brand(700)),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(label,
                        variant: TypeVariant.body,
                        weight: AppFontWeight.bold,
                        maxLines: 1),
                    const SizedBox(height: 1),
                    AppText(helper,
                        variant: TypeVariant.small, color: c.textMuted),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          control,
        ],
      ),
    );
  }
}
