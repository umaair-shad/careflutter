import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/state/auth_controller.dart';

/// Caregiver menu: profile summary, navigation rows, and sign out.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final name = me?.fullName.trim().isNotEmpty == true
        ? me!.fullName
        : 'Your profile';
    final initials = name.trim().isEmpty
        ? '?'
        : name
            .trim()
            .split(RegExp(r'\s+'))
            .take(2)
            .map((w) => w[0])
            .join()
            .toUpperCase();

    return AppScreen(
      title: 'More',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(Space.lg),
            decoration: BoxDecoration(
              color: c.brand(700),
              borderRadius: BorderRadius.circular(Radii.lg),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white.withValues(alpha: 0.18),
                  child: AppText(initials,
                      weight: AppFontWeight.bold, color: Colors.white),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(name,
                          variant: TypeVariant.lead,
                          weight: AppFontWeight.bold,
                          color: Colors.white,
                          maxLines: 1),
                      if (me?.phone.isNotEmpty == true)
                        AppText(me!.phone,
                            color: c.brand(100), maxLines: 1, numeric: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          _MenuGroup(children: [
            _MenuRow(
                icon: LucideIcons.wallet,
                label: 'Earnings',
                onTap: () => context.push('/caregiver/earnings')),
            _MenuRow(
                icon: LucideIcons.calendarClock,
                label: 'Availability',
                onTap: () => context.push('/caregiver/availability')),
            _MenuRow(
                icon: LucideIcons.userRound,
                label: 'My profile',
                onTap: () => context.push('/caregiver/profile')),
          ]),
          const SizedBox(height: Space.md),
          _MenuGroup(children: [
            _MenuRow(
                icon: LucideIcons.fileText,
                label: 'Reports',
                onTap: () => context.push('/caregiver/reports')),
            _MenuRow(
                icon: LucideIcons.bell,
                label: 'Notifications',
                onTap: () => context.push('/caregiver/notifications')),
            _MenuRow(
                icon: LucideIcons.settings,
                label: 'Settings',
                onTap: () => context.push('/settings')),
          ]),
          const SizedBox(height: Space.xl),
          AppButton(
            label: 'Sign out',
            variant: ButtonVariant.dangerOutline,
            icon: LucideIcons.logOut,
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
          ),
        ],
      ),
    );
  }

  // TODO(route): wire each row to its caregiver destination.
  void _soon(BuildContext context) =>
      AppToast.show(context, 'Coming soon');
}

class _MenuGroup extends StatelessWidget {
  const _MenuGroup({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                  height: 1,
                  color: c.border,
                  indent: 56,
                  endIndent: Space.md),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(
      {required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: Padding(
        padding:
            const EdgeInsets.symmetric(horizontal: Space.md, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.sm)),
              child: Icon(icon, size: 18, color: c.brand(700)),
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
