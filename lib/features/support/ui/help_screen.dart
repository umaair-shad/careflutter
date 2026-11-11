import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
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

const _faqs = <({String q, String a})>[
  (
    q: 'How do I book a caregiver?',
    a: 'Open Find Care, choose a caregiver that fits your need, pick a patient, '
        'address, date and time, then confirm. The caregiver is notified and '
        'confirms your request.',
  ),
  (
    q: 'How does payment work?',
    a: 'You can pay by cash at the visit or online. After a visit is completed '
        'you can confirm cash or pay via the app, and download a receipt from '
        'the Payments screen.',
  ),
  (
    q: 'Can I reschedule or cancel a booking?',
    a: 'Yes. Open the booking from Bookings and use Reschedule to pick a new '
        'date and time, or Cancel if your plans change, while the booking is '
        'still requested or confirmed.',
  ),
  (
    q: 'What is the SOS button for?',
    a: 'During an active visit you can send an SOS from the visit screen. It '
        'alerts our team and your emergency contacts so help can reach you '
        'quickly.',
  ),
  (
    q: 'Something went wrong on a visit. What do I do?',
    a: 'Raise a dispute from Account → Disputes. Describe what happened and our '
        'team will review it and follow up with you.',
  ),
];

/// A polished, static support page shared by both roles: contact actions, a
/// short FAQ, and the app version.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  Future<void> _launch(BuildContext context, Uri uri) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        AppToast.show(context, "Couldn't open that app", error: true);
      }
    } catch (_) {
      if (context.mounted) {
        AppToast.show(context, "Couldn't open that app", error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return AppScreen(
      title: 'Help & support',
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
                      AppText("We're here to help",
                          weight: AppFontWeight.bold, color: c.brand(800)),
                      const SizedBox(height: 2),
                      AppText(
                        'Reach our support team any day, 9am–9pm. We usually '
                        'reply within a few hours.',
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
          AppText('Contact us',
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
              color: c.textMuted),
          const SizedBox(height: Space.sm),
          _ContactRow(
            icon: LucideIcons.phone,
            label: 'Call us',
            value: _supportPhone,
            onTap: () => _launch(context, Uri.parse('tel:$_supportPhoneDigits')),
          ),
          const SizedBox(height: Space.sm),
          _ContactRow(
            icon: LucideIcons.messageCircle,
            label: 'WhatsApp',
            value: _supportPhone,
            onTap: () => _launch(
                context,
                Uri.parse(
                    'https://wa.me/${_supportPhoneDigits.replaceAll('+', '')}')),
          ),
          const SizedBox(height: Space.sm),
          _ContactRow(
            icon: LucideIcons.mail,
            label: 'Email',
            value: _supportEmail,
            onTap: () => _launch(context, Uri.parse('mailto:$_supportEmail')),
          ),
          const SizedBox(height: Space.xl),
          AppText('Frequently asked',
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
                  for (var i = 0; i < _faqs.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: c.border),
                    _FaqTile(question: _faqs[i].q, answer: _faqs[i].a),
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
                AppText('Version $_appVersion',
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
