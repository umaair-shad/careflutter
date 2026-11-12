import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../auth/state/auth_controller.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    final name = me?.fullName ?? t('p4CustomerB.account.nameFallback');
    final initials = name.trim().isEmpty
        ? '?'
        : name.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0]).join().toUpperCase();

    return AppScreen(
      title: t('p4CustomerB.account.title'),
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
                      if (me?.phone != null)
                        AppText(me!.phone, color: c.brand(100), maxLines: 1),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          _MenuGroup(children: [
            _MenuRow(icon: LucideIcons.users, label: t('p4CustomerB.account.patients'), onTap: () => context.push('/customer/patients')),
            _MenuRow(icon: LucideIcons.mapPin, label: t('p4CustomerB.account.addresses'), onTap: () => context.push('/customer/addresses')),
            _MenuRow(icon: LucideIcons.shieldAlert, label: t('p4Contacts.title'), onTap: () => context.push('/customer/contacts')),
            _MenuRow(icon: LucideIcons.wallet, label: t('p4CustomerB.account.payments'), onTap: () => context.push('/customer/payments')),
            _MenuRow(icon: LucideIcons.gavel, label: t('p4CustomerB.account.disputes'), onTap: () => context.push('/customer/disputes')),
          ]),
          const SizedBox(height: Space.md),
          _MenuGroup(children: [
            _MenuRow(
                icon: LucideIcons.user,
                label: t('p4CustomerB.account.editProfile'),
                onTap: () => context.push('/customer/edit-profile')),
            _MenuRow(
              icon: LucideIcons.globe,
              label: t('p4CustomerB.account.language'),
              trailing: AppText(locale == AppLocale.en ? 'English' : 'اردو',
                  variant: TypeVariant.small, color: c.textMuted),
              onTap: () => ref.read(settingsProvider.notifier).setLocale(
                  locale == AppLocale.en ? AppLocale.ur : AppLocale.en),
            ),
            _MenuRow(icon: LucideIcons.settings, label: t('p4CustomerB.account.settings'), onTap: () => context.push('/settings')),
            _MenuRow(icon: LucideIcons.circleHelp, label: t('p4CustomerB.account.help'), onTap: () => context.push('/help')),
          ]),
          const SizedBox(height: Space.xl),
          AppButton(
            label: t('p4CustomerB.account.signOut'),
            variant: ButtonVariant.dangerOutline,
            icon: LucideIcons.logOut,
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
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
              Divider(height: 1, color: c.border, indent: 56, endIndent: Space.md),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(
      {required this.icon, required this.label, this.trailing, required this.onTap});
  final IconData icon;
  final String label;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                  color: c.brand(50), borderRadius: BorderRadius.circular(Radii.sm)),
              child: Icon(icon, size: 18, color: c.brand(700)),
            ),
            const SizedBox(width: Space.md),
            Expanded(child: AppText(label, weight: AppFontWeight.semibold)),
            if (trailing != null) ...[trailing!, const SizedBox(width: Space.sm)],
            Icon(LucideIcons.chevronRight, color: c.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
