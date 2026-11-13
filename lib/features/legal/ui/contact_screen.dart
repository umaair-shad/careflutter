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

// TODO(real contact): swap these Care Saath support placeholders for the real
// support line, WhatsApp number and inbox before launch.
const _supportPhone = '+92 300 0000000';
const _supportPhoneDigits = '+923000000000';
const _supportEmail = 'support@caresaath.pk';

/// Static Contact page: call / WhatsApp / email actions plus a prominent
/// "not an emergency service" notice. Copy from the `p4Legal.contact`
/// namespace.
class ContactScreen extends ConsumerWidget {
  const ContactScreen({super.key});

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
    String tr(String k) => t('p4Legal.contact.$k');
    final cantOpen = tr('cantOpen');

    return AppScreen(
      title: tr('title'),
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ---- Intro ----------------------------------------------------
          AppText(tr('eyebrow').toUpperCase(),
              variant: TypeVariant.caption,
              weight: AppFontWeight.extrabold,
              color: c.primaryText),
          const SizedBox(height: Space.sm),
          AppText(tr('heroTitle'),
              variant: TypeVariant.h1, weight: AppFontWeight.extrabold),
          const SizedBox(height: Space.md),
          AppText(tr('intro'), color: c.textMuted),
          const SizedBox(height: Space.xxl),

          // ---- Channels -------------------------------------------------
          AppText(tr('getInTouch'),
              variant: TypeVariant.lead, weight: AppFontWeight.extrabold),
          const SizedBox(height: Space.md),
          Entrance(
            child: _RowGroup(
              children: [
                _ContactRow(
                  icon: LucideIcons.phone,
                  label: tr('call'),
                  value: _supportPhone,
                  onTap: () => _launch(
                      context, Uri.parse('tel:$_supportPhoneDigits'), cantOpen),
                ),
                _ContactRow(
                  icon: LucideIcons.messageCircle,
                  label: tr('whatsapp'),
                  value: _supportPhone,
                  onTap: () => _launch(
                      context,
                      Uri.parse(
                          'https://wa.me/${_supportPhoneDigits.replaceAll('+', '')}'),
                      cantOpen),
                ),
                _ContactRow(
                  icon: LucideIcons.mail,
                  label: tr('email'),
                  value: _supportEmail,
                  onTap: () => _launch(
                      context, Uri.parse('mailto:$_supportEmail'), cantOpen),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.clock, size: 15, color: c.textSubtle),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppText(tr('hoursNote'),
                    variant: TypeVariant.caption, color: c.textSubtle),
              ),
            ],
          ),
          const SizedBox(height: Space.xxl),

          // ---- Emergency notice ----------------------------------------
          Entrance(
            delay: const Duration(milliseconds: 90),
            child: _EmergencyNotice(
              title: tr('emergencyTitle'),
              body: tr('emergencyBody'),
            ),
          ),
          const SizedBox(height: Space.lg),
        ],
      ),
    );
  }
}

/// A bordered surface holding contact rows split by hairlines.
class _RowGroup extends StatelessWidget {
  const _RowGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.lg + 1),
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
                  // AppText pins digit-only strings to LTR, so the support
                  // number never reorders in Urdu.
                  AppText(value,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      numeric: true,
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

/// A high-visibility notice that Care Saath is not an emergency service — the
/// page's single filled element, in solid marigold (never a gradient).
class _EmergencyNotice extends StatelessWidget {
  const _EmergencyNotice({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    // Fixed (light-palette) marigold so white text stays legible in both
    // themes — the same approach the brand hero chrome uses.
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: CareColors.accentFixed(700),
        borderRadius: BorderRadius.circular(Radii.lg + 2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: const Icon(LucideIcons.siren, color: Colors.white, size: 24),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(title,
                    variant: TypeVariant.lead,
                    weight: AppFontWeight.extrabold,
                    color: Colors.white),
                const SizedBox(height: Space.xs),
                AppText(body, color: Colors.white.withValues(alpha: 0.92)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
