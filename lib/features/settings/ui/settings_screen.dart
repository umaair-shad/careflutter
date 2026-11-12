import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/segmented.dart';

/// App settings: appearance, language and text size. Each preference is a
/// grouped card with a [Segmented] control bound to the [settingsProvider].
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final t = ref.watch(translateProvider);

    return AppScreen(
      title: t('p4Misc.settings.title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingCard(
            label: t('p4Misc.settings.appearance'),
            helper: t('p4Misc.settings.appearanceHelper'),
            control: Segmented<ThemePref>(
              value: settings.themePref,
              onChanged: controller.setThemePref,
              options: [
                SegmentOption(ThemePref.system, t('p4Misc.settings.system')),
                SegmentOption(ThemePref.light, t('p4Misc.settings.light')),
                SegmentOption(ThemePref.dark, t('p4Misc.settings.dark')),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          _SettingCard(
            label: t('p4Misc.settings.language'),
            helper: t('p4Misc.settings.languageHelper'),
            control: Segmented<AppLocale>(
              value: settings.locale,
              onChanged: controller.setLocale,
              options: [
                SegmentOption(AppLocale.en, t('p4Misc.settings.english')),
                const SegmentOption(AppLocale.ur, 'اردو'),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          _SettingCard(
            label: t('p4Misc.settings.textSize'),
            helper: t('p4Misc.settings.textSizeHelper'),
            control: Segmented<TextSize>(
              value: settings.textSize,
              onChanged: controller.setTextSize,
              options: [
                SegmentOption(TextSize.small, t('p4Misc.settings.small')),
                SegmentOption(TextSize.medium, t('p4Misc.settings.medium')),
                SegmentOption(TextSize.large, t('p4Misc.settings.large')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled settings group: title, helper subtext and a control, wrapped in a
/// bordered surface card.
class _SettingCard extends StatelessWidget {
  const _SettingCard({
    required this.label,
    required this.helper,
    required this.control,
  });

  final String label;
  final String helper;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(label,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.textMuted),
          const SizedBox(height: Space.xs),
          AppText(helper, variant: TypeVariant.caption, color: c.textMuted),
          const SizedBox(height: Space.md),
          control,
        ],
      ),
    );
  }
}
