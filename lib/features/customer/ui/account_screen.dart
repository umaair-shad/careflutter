import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../auth/state/auth_controller.dart';

/// The customer's account menu: who you are, then the canonical settings
/// pattern — calm bordered groups of hairline-divided rows.
///
/// A menu has no single dominant element, so it carries no teal hero: the
/// warmth comes from the mint avatar well and the uniform mint icon chips.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    final name = me?.fullName.trim().isNotEmpty == true
        ? me!.fullName
        : t('p4CustomerB.account.nameFallback');

    return AppScreen(
      title: t('p4CustomerB.account.title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Entrance(
            child: _IdentityCard(
              name: name,
              phone: me?.phone,
              email: me?.email,
              editLabel: t('p4CustomerB.account.editProfile'),
              onEdit: () => context.push('/customer/edit-profile'),
            ),
          ),
          const SizedBox(height: Space.xl),
          Entrance(
            delay: const Duration(milliseconds: 60),
            child: _MenuGroup(children: [
              _MenuRow(
                  icon: LucideIcons.users,
                  label: t('p4CustomerB.account.patients'),
                  onTap: () => context.push('/customer/patients')),
              _MenuRow(
                  icon: LucideIcons.mapPin,
                  label: t('p4CustomerB.account.addresses'),
                  onTap: () => context.push('/customer/addresses')),
              _MenuRow(
                  icon: LucideIcons.shieldAlert,
                  label: t('p4Contacts.title'),
                  onTap: () => context.push('/customer/contacts')),
              _MenuRow(
                  icon: LucideIcons.wallet,
                  label: t('p4CustomerB.account.payments'),
                  onTap: () => context.push('/customer/payments')),
              _MenuRow(
                  icon: LucideIcons.gavel,
                  label: t('p4CustomerB.account.disputes'),
                  onTap: () => context.push('/customer/disputes')),
            ]),
          ),
          const SizedBox(height: Space.md),
          Entrance(
            delay: const Duration(milliseconds: 110),
            child: _MenuGroup(children: [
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
              _MenuRow(
                  icon: LucideIcons.settings,
                  label: t('p4CustomerB.account.settings'),
                  onTap: () => context.push('/settings')),
              _MenuRow(
                  icon: LucideIcons.circleHelp,
                  label: t('p4CustomerB.account.help'),
                  onTap: () => context.push('/help')),
            ]),
          ),
          const SizedBox(height: Space.xl),
          Entrance(
            delay: const Duration(milliseconds: 160),
            child: _MenuGroup(children: [
              _MenuRow(
                icon: LucideIcons.logOut,
                label: t('p4CustomerB.account.signOut'),
                tone: c.feedback('danger600'),
                chevron: false,
                onTap: () =>
                    ref.read(authControllerProvider.notifier).signOut(),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Who is signed in — a calm surface card with a mint avatar well, the name as
/// the loudest thing on the screen, contact details beneath, and an edit
/// affordance that opens the same profile editor as the menu row.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({
    required this.name,
    required this.phone,
    required this.email,
    required this.editLabel,
    required this.onEdit,
  });
  final String name;
  final String? phone;
  final String? email;
  final String editLabel;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: c.isDark ? 0.4 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
            child: Avatar(name: name, size: 64),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(name,
                    variant: TypeVariant.title,
                    weight: AppFontWeight.extrabold,
                    maxLines: 1),
                if (phone?.isNotEmpty == true) ...[
                  const SizedBox(height: 2),
                  AppText(phone!,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1,
                      numeric: true),
                ],
                if (email?.isNotEmpty == true) ...[
                  const SizedBox(height: 1),
                  AppText(email!,
                      variant: TypeVariant.small,
                      color: c.textMuted,
                      maxLines: 1),
                ],
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Tooltip(
            message: editLabel,
            child: PressScale(
              onTap: onEdit,
              child: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.brand(50),
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(color: c.brand(100)),
                ),
                child: Icon(LucideIcons.pencil, size: 18, color: c.brand(700)),
              ),
            ),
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
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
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

/// One settings row: mint icon chip, bold label, optional trailing value,
/// chevron. [tone] turns the row destructive (icon + label in danger, no
/// chevron) — used for sign out.
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.tone,
    this.chevron = true,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;
  final Color? tone;
  final bool chevron;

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
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: destructive ? c.dangerSoft : c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(icon, size: 19, color: fg),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppText(label,
                  weight: AppFontWeight.bold,
                  color: destructive ? fg : c.text,
                  maxLines: 1),
            ),
            if (trailing != null) ...[trailing!, const SizedBox(width: Space.sm)],
            if (chevron)
              Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}
