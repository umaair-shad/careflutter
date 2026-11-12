import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../auth/state/auth_controller.dart';

/// Caregiver menu: profile summary, navigation rows, and sign out.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final name = me?.fullName.trim().isNotEmpty == true
        ? me!.fullName
        : t('p4CaregiverB.more.yourProfile');

    return AppScreen(
      title: t('p4CaregiverB.more.title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Entrance(
            child: PremiumCard(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [c.brand(700), c.brand(900)],
              ),
              child: Row(
                children: [
                  Avatar(name: name, onDark: true, size: 58),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(name,
                            variant: TypeVariant.lead,
                            weight: AppFontWeight.extrabold,
                            color: Colors.white,
                            maxLines: 1),
                        if (me?.phone.isNotEmpty == true)
                          AppText(me!.phone,
                              color: CareColors.brandFixed(100),
                              maxLines: 1,
                              numeric: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 70),
            child: _MenuGroup(children: [
              _MenuRow(
                  icon: LucideIcons.wallet,
                  tint: c.brand(600),
                  label: t('p4CaregiverB.more.earnings'),
                  onTap: () => context.push('/caregiver/earnings')),
              _MenuRow(
                  icon: LucideIcons.calendarClock,
                  tint: c.feedback('info600'),
                  label: t('p4CaregiverB.more.availability'),
                  onTap: () => context.push('/caregiver/availability')),
              _MenuRow(
                  icon: LucideIcons.userRound,
                  tint: c.accent(500),
                  label: t('p4CaregiverB.more.myProfile'),
                  onTap: () => context.push('/caregiver/profile')),
            ]),
          ),
          const SizedBox(height: Space.md),
          Entrance(
            delay: const Duration(milliseconds: 140),
            child: _MenuGroup(children: [
              _MenuRow(
                  icon: LucideIcons.fileText,
                  tint: c.feedback('success600'),
                  label: t('p4CaregiverB.more.reports'),
                  onTap: () => context.push('/caregiver/reports')),
              _MenuRow(
                  icon: LucideIcons.bell,
                  tint: c.accent(500),
                  label: t('p4CaregiverB.more.notifications'),
                  onTap: () => context.push('/caregiver/notifications')),
              _MenuRow(
                  icon: LucideIcons.settings,
                  tint: c.brand(600),
                  label: t('p4CaregiverB.more.settings'),
                  onTap: () => context.push('/settings')),
              _MenuRow(
                  icon: LucideIcons.circleHelp,
                  tint: c.feedback('info600'),
                  label: t('p4CaregiverB.more.helpSupport'),
                  onTap: () => context.push('/help')),
            ]),
          ),
          const SizedBox(height: Space.xl),
          AppButton(
            label: t('p4CaregiverB.more.signOut'),
            variant: ButtonVariant.dangerOutline,
            icon: LucideIcons.logOut,
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
          ),
        ],
      ),
    );
  }
}

class _MenuGroup extends StatelessWidget {
  const _MenuGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PremiumCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  color: c.border,
                  indent: 60,
                  endIndent: Space.lg),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.tint});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final base = tint ?? c.brand(600);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: Space.lg, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: base.withValues(alpha: c.isDark ? 0.24 : 0.12),
                  borderRadius: BorderRadius.circular(Radii.sm + 2)),
              child: Icon(icon, size: 18, color: base),
            ),
            const SizedBox(width: Space.md),
            Expanded(child: AppText(label, weight: AppFontWeight.semibold)),
            Icon(LucideIcons.chevronRight, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
