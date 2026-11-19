import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n/translate.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import '../support_channels.dart';
import 'app_text.dart';
import 'tinted_icon.dart';
import 'toast.dart';

/// A public emergency number. The app deliberately carries **no** personal
/// family/doctor contacts: those are private to the web app. This list is the
/// single source of truth for both roles' SOS surfaces — change a number or
/// colour here and customer + caregiver update together.
typedef PublicEmergencyService = ({
  IconData icon,
  IconTone tone,
  String labelKey,
  String number,
  String tel,
});

const List<PublicEmergencyService> publicEmergencyServices = [
  (
    icon: LucideIcons.shieldAlert,
    tone: IconTone.blue,
    labelKey: 'common.emergency.police',
    number: '15',
    tel: 'tel:15',
  ),
  (
    icon: LucideIcons.ambulance,
    tone: IconTone.rose,
    labelKey: 'common.emergency.ambulance',
    number: '1122',
    tel: 'tel:1122',
  ),
  (
    icon: LucideIcons.heartPulse,
    tone: IconTone.emerald,
    labelKey: 'common.emergency.edhi',
    number: '115',
    tel: 'tel:115',
  ),
  (
    icon: LucideIcons.phoneCall,
    tone: IconTone.violet,
    labelKey: 'common.emergency.helpline',
    number: supportPhoneDisplay,
    tel: 'tel:$supportPhoneDial',
  ),
];

/// Tappable list of public emergency services. Shown inside the SOS sheet for
/// both roles. No family or doctor numbers are ever rendered here.
class EmergencyServicesList extends StatelessWidget {
  const EmergencyServicesList({super.key, required this.t});

  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              TintedIcon(
                icon: LucideIcons.siren,
                tone: IconTone.danger,
                size: 32,
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppText(t('common.emergency.servicesTitle'),
                        variant: TypeVariant.small,
                        weight: AppFontWeight.bold),
                    AppText(t('common.emergency.servicesHint'),
                        variant: TypeVariant.caption, color: c.textMuted),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          for (final service in publicEmergencyServices) ...[
            _ServiceRow(service: service, t: t),
            if (service != publicEmergencyServices.last)
              const SizedBox(height: Space.xs),
          ],
        ],
      ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.service, required this.t});

  final PublicEmergencyService service;
  final Translate t;

  Future<void> _call(BuildContext context) async {
    final uri = Uri.parse(service.tel);
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (context.mounted) {
          AppToast.show(context, service.number, error: true);
        }
      }
    } catch (_) {
      if (context.mounted) AppToast.show(context, service.number, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _call(context),
        borderRadius: BorderRadius.circular(Radii.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: Space.xs, vertical: Space.xs),
          child: Row(
            children: [
              TintedIcon(icon: service.icon, tone: service.tone, size: 32),
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppText(t(service.labelKey),
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    maxLines: 1),
              ),
              AppText(service.number,
                  variant: TypeVariant.small,
                  weight: AppFontWeight.extrabold,
                  color: c.primaryText,
                  numeric: true,
                  maxLines: 1),
            ],
          ),
        ),
      ),
    );
  }
}
