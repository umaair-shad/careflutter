import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/toast.dart';

// TODO(real contact): swap these CareSaath support placeholders for the real
// support line, WhatsApp number and inbox before launch.
const _supportPhone = '+92 300 0000000';
const _supportPhoneDigits = '+923000000000';
const _supportEmail = 'support@caresaath.pk';
const _appVersion = '1.0.0';

// FAQ entries live under `p4Misc.help.faq.<key>.{q,a}`; the UI renders one tile
// per key in order.
const _faqKeys = ['book', 'payment', 'reschedule', 'sos', 'wrong'];

/// A polished, static support page shared by both roles: contact actions, a
/// short FAQ, and the app version.
class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  Future<void> _launch(BuildContext context, Uri uri, String failMsg) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        AppToast.show(context, failMsg, error: true);
      }
    } catch (_) {
      if (context.mounted) {
        AppToast.show(context, failMsg, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final cantOpen = t('p4Misc.help.cantOpen');
    return AppScreen(
      title: t('p4Misc.help.title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(Space.lg),
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.lg),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.lifeBuoy, color: c.brand(600), size: 22),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(t('p4Misc.help.bannerTitle'),
                          weight: AppFontWeight.bold, color: c.brand(800)),
                      const SizedBox(height: 2),
                      AppText(
                        t('p4Misc.help.bannerBody'),
                        variant: TypeVariant.small,
                        color: c.brand(800),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          AppText(t('p4Misc.help.contactHeading'),
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
              color: c.textMuted),
          const SizedBox(height: Space.sm),
          _ContactRow(
            icon: LucideIcons.phone,
            label: t('p4Misc.help.callUs'),
            value: _supportPhone,
            onTap: () =>
                _launch(context, Uri.parse('tel:$_supportPhoneDigits'), cantOpen),
          ),
          const SizedBox(height: Space.sm),
          _ContactRow(
            icon: LucideIcons.messageCircle,
            label: t('p4Misc.help.whatsapp'),
            value: _supportPhone,
            onTap: () => _launch(
                context,
                Uri.parse(
                    'https://wa.me/${_supportPhoneDigits.replaceAll('+', '')}'),
                cantOpen),
          ),
          const SizedBox(height: Space.sm),
          _ContactRow(
            icon: LucideIcons.mail,
            label: t('p4Misc.help.email'),
            value: _supportEmail,
            onTap: () =>
                _launch(context, Uri.parse('mailto:$_supportEmail'), cantOpen),
          ),
          const SizedBox(height: Space.xl),
          AppText(t('p4Misc.help.faqHeading'),
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
              color: c.textMuted),
          const SizedBox(height: Space.sm),
          Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: c.border),
            ),
            child: Theme(
              data: Theme.of(context).copyWith(
                dividerColor: Colors.transparent,
                splashColor: Colors.transparent,
              ),
              child: Column(
                children: [
                  for (var i = 0; i < _faqKeys.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: c.border),
                    _FaqTile(
                      question: t('p4Misc.help.faq.${_faqKeys[i]}.q'),
                      answer: t('p4Misc.help.faq.${_faqKeys[i]}.a'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.xl),
          Center(
            child: Column(
              children: [
                AppText('CareSaath',
                    weight: AppFontWeight.bold, color: c.textMuted),
                const SizedBox(height: 2),
                AppText(t('p4Misc.help.version', {'v': _appVersion}),
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    numeric: true),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md)),
              child: Icon(icon, color: c.brand(700), size: 20),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(label, weight: AppFontWeight.bold, maxLines: 1),
                  const SizedBox(height: 2),
                  AppText(value,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.question, required this.answer});
  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding:
          const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 2),
      childrenPadding:
          const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
      iconColor: c.brand(700),
      collapsedIconColor: c.textMuted,
      title: AppText(question, weight: AppFontWeight.semibold),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: AppText(answer, variant: TypeVariant.small, color: c.textMuted),
        ),
      ],
    );
  }
}
