import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/profile_identity_card.dart';
import '../../../shared/widgets/sign_out_confirm.dart';
import '../../../shared/widgets/tinted_icon.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/domain/app_role.dart';
import '../../auth/state/auth_controller.dart';
import '../data/caregiver_providers.dart';
import '../domain/enums.dart';
import 'cg_profile_screen.dart' show caregiverProfileProvider;

/// GET /caregiver/profile — the single source of truth for the emergency
/// availability switch (`acceptingImmediate`). Live location is not a setting:
/// GPS permission is taken after login and used only while an accepted visit is
/// in progress, to show the family the caregiver's distance/ETA.
final cgShareStatusProvider = FutureProvider.autoDispose<bool>((ref) async {
  final p = await ref.watch(caregiverApiProvider).getProfile();
  return p.acceptingImmediate;
});

/// Caregiver menu: profile summary, the day-to-day work switches, navigation
/// rows, and sign out.
///
/// A menu has no single dominant element, so it carries no teal hero: the
/// warmth comes from mint avatar/icon chips on calm bordered groups.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final specialty =
        ref.watch(caregiverProfileProvider).asData?.value.profile.specialty;
    final roleLabel = switch (specialty) {
      Specialty.doctor => 'Doctor',
      Specialty.nursing => 'Nurse',
      Specialty.physiotherapy => 'Physiotherapist',
      Specialty.postSurgeryCare || Specialty.elderlyCare || null => 'Caregiver',
    };
    final name = me?.fullName.trim().isNotEmpty == true
        ? me!.fullName
        : 'Caregiver';

    return AppScreen(
      title: t('p4CaregiverB.more.title'),
      onRefresh: () async {
        ref.invalidate(caregiverProfileProvider);
        ref.invalidate(cgShareStatusProvider);
        await ref.read(authControllerProvider.notifier).reloadMe();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Entrance(
            child: ProfileIdentityCard(
              name: name,
              photoUrl: me?.photoUrl,
              phone: me?.phone,
              email: me?.email,
              role: AppRole.caregiver,
              roleLabel: roleLabel,
              editLabel: t('p4CaregiverB.profile.title'),
              onEdit: () => context.push('/caregiver/profile'),
            ),
          ),
          const SizedBox(height: Space.lg),
          const Entrance(
            delay: Duration(milliseconds: 50),
            child: _WorkStatusGroup(),
          ),
          const SizedBox(height: Space.xl),
          Entrance(
            delay: const Duration(milliseconds: 70),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader('WORK'),
                _MenuGroup(children: [
                  if (specialty == Specialty.doctor)
                    _MenuRow(
                        icon: LucideIcons.video,
                        iconTone: IconTone.emerald,
                        label: 'Video Teleconsultations',
                        onTap: () =>
                            context.push('/caregiver/teleconsultations')),
                  _MenuRow(
                      icon: LucideIcons.wallet,
                      iconTone: IconTone.emerald,
                      label: t('p4CaregiverB.more.earnings'),
                      onTap: () => context.push('/caregiver/earnings')),
                  _MenuRow(
                      icon: LucideIcons.fileText,
                      iconTone: IconTone.violet,
                      label: t('p4CaregiverB.more.reports'),
                      onTap: () => context.push('/caregiver/reports')),
                ]),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader('ALERTS'),
                _MenuGroup(children: [
                  _MenuRow(
                      icon: LucideIcons.bell,
                      iconTone: IconTone.amber,
                      label: t('p4CaregiverB.more.notifications'),
                      onTap: () => context.push('/caregiver/notifications')),
                ]),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 145),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader('PREFERENCES'),
                _MenuGroup(children: [
                  _MenuRow(
                      icon: LucideIcons.user,
                      iconTone: IconTone.violet,
                      label: t('p4CustomerB.account.editProfile'),
                      onTap: () => context.push('/caregiver/profile?edit=1')),
                  _MenuRow(
                      icon: LucideIcons.bellRing,
                      iconTone: IconTone.amber,
                      label: t('p4CgVisit.prefs.notifTitle'),
                      onTap: () => context.push('/settings/notifications')),
                  _MenuRow(
                      icon: LucideIcons.settings,
                      iconTone: IconTone.slate,
                      label: t('p4CaregiverB.more.settings'),
                      onTap: () => context.push('/settings')),
                ]),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 170),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader('SUPPORT'),
                _MenuGroup(children: [
                  _MenuRow(
                      icon: LucideIcons.circleHelp,
                      iconTone: IconTone.blue,
                      label: t('p4CaregiverB.more.helpSupport'),
                      onTap: () => context.push('/help')),
                  _MenuRow(
                      icon: LucideIcons.info,
                      iconTone: IconTone.slate,
                      label: 'About CareSaath',
                      onTap: () => context.push('/legal/about')),
                  _MenuRow(
                      icon: LucideIcons.fileText,
                      iconTone: IconTone.slate,
                      label: t('p4Legal.terms.title'),
                      onTap: () => context.push('/legal/terms')),
                  _MenuRow(
                      icon: LucideIcons.shield,
                      iconTone: IconTone.slate,
                      label: t('p4Legal.privacy.title'),
                      onTap: () => context.push('/legal/privacy')),
                  _MenuRow(
                    icon: LucideIcons.logOut,
                    label: t('p4CaregiverB.more.signOut'),
                    tone: c.feedback('danger600'),
                    chevron: false,
                    onTap: () => confirmSignOut(context, ref),
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.sm),
      child: AppText(
        title,
        variant: TypeVariant.caption,
        weight: AppFontWeight.extrabold,
        color: context.care.textMuted,
      ),
    );
  }
}

/// The day-to-day work status: "available now" opts the caregiver into instant
/// emergency requests. There is no location switch — the GPS granted after login
/// is used only during an accepted visit to show the family a live distance.
class _WorkStatusGroup extends ConsumerStatefulWidget {
  const _WorkStatusGroup();

  @override
  ConsumerState<_WorkStatusGroup> createState() => _WorkStatusGroupState();
}

class _WorkStatusGroupState extends ConsumerState<_WorkStatusGroup> {
  bool? _override;
  bool _togglingNow = false;

  /// Available now — relocated from the availability screen: optimistic flip,
  /// authoritative value from the response, rollback + toast on failure.
  Future<void> _toggleNow(bool v) async {
    setState(() {
      _override = v;
      _togglingNow = true;
    });
    try {
      final res = await ref.read(caregiverApiProvider).setAvailableNow(v);
      if (!mounted) return;
      setState(() => _override = res.acceptingImmediate);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _override = !v);
      AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _togglingNow = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    final t = ref.watch(translateProvider);
    final async = ref.watch(cgShareStatusProvider);
    final on = _override ?? async.value ?? false;
    final borderWidth = on ? 1.5 : 1.0;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(
          color: on
              ? (c.isDark ? c.brand(700) : c.feedback('success200'))
              : c.border,
          width: borderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: c.isDark ? 0.20 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.card - borderWidth),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: Space.md, vertical: Space.sm + 2),
              color: on
                  ? (c.isDark ? c.brand(950) : const Color(0xFFECFDF5))
                  : c.surfaceMuted,
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: on ? const Color(0xFF10B981) : c.textMuted,
                      shape: BoxShape.circle,
                      boxShadow: on
                          ? [
                              BoxShadow(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.5),
                                blurRadius: 6,
                                spreadRadius: 2,
                              )
                            ]
                          : null,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: AppText(
                      on
                          ? (locale == AppLocale.ur
                              ? 'ہنگامی دوروں کے لیے دستیاب اور لائیو ہیں'
                              : 'Active for Emergency Visits')
                          : (locale == AppLocale.ur
                              ? 'صرف شیڈولڈ وزٹس (ہنگامی دستیابی بند ہے)'
                              : 'Scheduled Visits Only (Emergency Off)'),
                      variant: TypeVariant.small,
                      weight: AppFontWeight.bold,
                      color: on
                          ? (c.isDark
                              ? c.brand(200)
                              : const Color(0xFF047857))
                          : c.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: on
                  ? (c.isDark ? c.brand(900) : const Color(0xFFA7F3D0))
                  : c.border,
            ),
            _ToggleRow(
              icon: LucideIcons.zap,
              label: locale == AppLocale.ur
                  ? 'ہنگامی دستیابی'
                  : 'Emergency Availability',
              subtitle: locale == AppLocale.ur
                  ? 'فوری اور ہنگامی بکنگ قبول کریں۔ شیڈولڈ وزٹس ہمیشہ فعال رہتے ہیں۔'
                  : 'Accept instant emergency bookings. Scheduled visits remain active.',
              value: on,
              onChanged: _togglingNow ? null : _toggleNow,
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: c.border,
              indent: Space.md,
              endIndent: Space.md,
            ),
            _InfoRow(
              icon: LucideIcons.locateFixed,
              label: t('p4CgVisit.prefs.shareLocationTitle'),
              subtitle: t('p4CgVisit.prefs.shareLocationVisitSubtitle'),
              trailingLabel: t('p4CgVisit.prefs.visitOnly'),
            ),
          ],
        ),
      ),
    );
  }
}

/// One switch row: mint icon chip, bold label, muted explanation, switch.
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      color: Colors.transparent,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: value ? c.brand(100) : c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, color: c.brand(700), size: 19),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(label, weight: AppFontWeight.bold, maxLines: 2),
                const SizedBox(height: 2),
                AppText(subtitle,
                    variant: TypeVariant.small,
                    color: c.textMuted,
                    maxLines: null),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Switch(
            value: value,
            activeThumbColor: Colors.white,
            activeTrackColor: c.brand(600),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// An informational row for capabilities that are always on. It uses the same
/// mint chip/typography as a switch row but deliberately has no switch.
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.trailingLabel,
  });
  final IconData icon;
  final String label;
  final String subtitle;
  final String trailingLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.brand(100),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(icon, color: c.brand(700), size: 19),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(label, weight: AppFontWeight.bold, maxLines: 2),
                const SizedBox(height: 2),
                AppText(subtitle,
                    variant: TypeVariant.small,
                    color: c.textMuted,
                    maxLines: null),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: Space.sm, vertical: 4),
            decoration: BoxDecoration(
              color: c.brand(50),
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: AppText(trailingLabel,
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: c.brand(700)),
          ),
        ],
      ),
    );
  }
}

/// A bordered group of settings rows, hairline-divided.
class _MenuGroup extends StatelessWidget {
  const _MenuGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  thickness: 1,
                  color: c.border,
                  indent: Space.md,
                  endIndent: Space.md),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// One settings row: mint icon chip, bold label, chevron. [tone] turns the
/// row destructive (icon + label in danger) — used for sign out.
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone,
    this.chevron = true,
    this.iconTone = IconTone.teal,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? tone;
  final bool chevron;
  final IconTone iconTone;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final destructive = tone != null;
    final fg = tone ?? c.brand(700);
    return PressScale(
      onTap: onTap,
      scale: 0.995,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            TintedIcon(
              icon: icon,
              tone: destructive ? IconTone.danger : iconTone,
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppText(label,
                  weight: AppFontWeight.bold,
                  color: destructive ? fg : c.text,
                  maxLines: 1),
            ),
            if (chevron)
              Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}
