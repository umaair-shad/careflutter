import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/entrance.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/toast.dart';
import '../../legal/data/editorial_api.dart';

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
    final info = ref.watch(editorialContactInfoProvider).asData?.value ??
        EditorialContactInfo.defaults;
    return AppScreen(
      title: t('p4Misc.help.title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The page's single filled element: a solid teal support banner.
          Entrance(
            child: Container(
              padding: const EdgeInsets.all(Space.lg),
              decoration: BoxDecoration(
                color: CareColors.brandFixed(700),
                borderRadius: BorderRadius.circular(Radii.card),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                    child: const Icon(LucideIcons.lifeBuoy,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(t('p4Misc.help.bannerTitle'),
                            variant: TypeVariant.lead,
                            weight: AppFontWeight.extrabold,
                            color: Colors.white),
                        const SizedBox(height: 2),
                        AppText(t('p4Misc.help.bannerBody'),
                            variant: TypeVariant.small,
                            color: CareColors.brandFixed(100)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.xxl),

          // ---- Contact ---------------------------------------------------
          AppText(t('p4Misc.help.contactHeading'),
              variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
          const SizedBox(height: Space.md),
          Entrance(
            delay: const Duration(milliseconds: 60),
            child: _RowGroup(
              children: [
                _ContactRow(
                  icon: LucideIcons.phone,
                  label: t('p4Misc.help.callUs'),
                  value: info.phone,
                  onTap: () => _launch(
                      context, Uri.parse('tel:${info.phoneDial}'), cantOpen),
                ),
                _ContactRow(
                  icon: LucideIcons.messageCircle,
                  label: 'WhatsApp',
                  value: info.whatsapp,
                  onTap: () => _launch(
                    context,
                    Uri.parse('https://wa.me/${info.whatsappDigits}'),
                    cantOpen,
                  ),
                ),
                _ContactRow(
                  icon: LucideIcons.mail,
                  label: t('p4Misc.help.email'),
                  value: info.email,
                  onTap: () => _launch(
                      context, Uri.parse('mailto:${info.email}'), cantOpen),
                ),
                _ContactRow(
                  icon: LucideIcons.mapPin,
                  label: 'Head Office',
                  value: '${info.address}\n${info.hours}',
                  onTap: () {},
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xxl),

          // ---- FAQ -------------------------------------------------------
          AppText(t('p4Misc.help.faqHeading'),
              variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
          const SizedBox(height: Space.md),
          Entrance(
            delay: const Duration(milliseconds: 120),
            child: _RowGroup(
              children: [
                for (final key in _faqKeys)
                  _FaqTile(
                    question: t('p4Misc.help.faq.$key.q'),
                    answer: t('p4Misc.help.faq.$key.a'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.xxl),
          Center(
            child: Column(
              children: [
                AppText('CareSaath',
                    variant: TypeVariant.small,
                    weight: AppFontWeight.bold,
                    color: c.textMuted),
                const SizedBox(height: 2),
                AppText(t('p4Misc.help.version', {'v': _appVersion}),
                    variant: TypeVariant.caption,
                    color: c.textSubtle,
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

/// A bordered surface holding settings-style rows split by hairlines.
class _RowGroup extends StatelessWidget {
  const _RowGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      // Clip so a row's ink/expansion never paints over the rounded corners.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md,
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// A support channel row: mint icon chip, label, the number/address beneath it,
/// and a chevron.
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
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Space.md, vertical: Space.md),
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
                  AppText(label,
                      variant: TypeVariant.body,
                      weight: AppFontWeight.bold,
                      maxLines: 1),
                  const SizedBox(height: 1),
                  // AppText keeps digit-only strings LTR, so the number never
                  // reorders in Urdu.
                  AppText(value,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            Icon(LucideIcons.chevronRight, color: c.textSubtle, size: 18),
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
    return Theme(
      data: Theme.of(context).copyWith(
        dividerColor: Colors.transparent,
        splashColor: Colors.transparent,
      ),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding:
            const EdgeInsets.symmetric(horizontal: Space.md, vertical: 2),
        childrenPadding:
            const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.lg),
        iconColor: c.primaryText,
        collapsedIconColor: c.textSubtle,
        title: AppText(question,
            variant: TypeVariant.body, weight: AppFontWeight.bold),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: AppText(answer, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}
