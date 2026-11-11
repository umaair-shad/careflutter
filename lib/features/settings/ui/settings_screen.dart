import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

    return AppScreen(
      title: 'Settings',
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingCard(
            label: 'Appearance',
            helper: 'Choose how the app looks, or follow your device.',
            control: Segmented<ThemePref>(
              value: settings.themePref,
              onChanged: controller.setThemePref,
              options: const [
                SegmentOption(ThemePref.system, 'System'),
                SegmentOption(ThemePref.light, 'Light'),
                SegmentOption(ThemePref.dark, 'Dark'),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          _SettingCard(
            label: 'Language',
            helper: 'Switch between English and Urdu.',
            control: Segmented<AppLocale>(
              value: settings.locale,
              onChanged: controller.setLocale,
              options: const [
                SegmentOption(AppLocale.en, 'English'),
                SegmentOption(AppLocale.ur, 'اردو'),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          _SettingCard(
            label: 'Text size',
            helper: 'Make text smaller or larger for easier reading.',
            control: Segmented<TextSize>(
              value: settings.textSize,
              onChanged: controller.setTextSize,
              options: const [
                SegmentOption(TextSize.small, 'Small'),
                SegmentOption(TextSize.medium, 'Medium'),
                SegmentOption(TextSize.large, 'Large'),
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
