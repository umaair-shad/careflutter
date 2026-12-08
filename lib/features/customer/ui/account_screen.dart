import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/messages_provider.dart';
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
import '../../auth/domain/app_role.dart';
import '../../auth/state/auth_controller.dart';
import '../data/customer_providers.dart';

/// The customer's account menu: who you are, then the canonical settings
/// pattern — calm bordered groups of hairline-divided rows.
///
/// A menu has no single dominant element, so it carries no teal hero: the
/// warmth comes from the mint avatar well and the uniform mint icon chips.
final _customerMyRatingProvider =
    FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  try {
    final res = await ref
        .read(customerDioProvider)
        .get<dynamic>('/customer/my-rating');
    return res.data is Map ? Map<String, dynamic>.from(res.data as Map) : null;
  } catch (_) {
    return null;
  }
});

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final name = me?.fullName.trim().isNotEmpty == true
        ? me!.fullName
        : t('p4CustomerB.account.nameFallback');

    return AppScreen(
      title: t('p4CustomerB.account.title'),
      onRefresh: () async {
        ref.invalidate(customerPatientsProvider);
        ref.invalidate(customerAddressesProvider);
        ref.invalidate(customerUnreadCountProvider);
        ref.invalidate(_customerMyRatingProvider);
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
              role: AppRole.customer,
              roleLabel: 'Care Seeker',
              editLabel: t('p4CustomerB.account.editProfile'),
              onEdit: () => context.push('/customer/edit-profile'),
            ),
          ),
          Consumer(builder: (context, ref, _) {
            final rating = ref.watch(_customerMyRatingProvider).value;
            final count = (rating?['ratingCount'] as num?)?.toInt() ?? 0;
            final avg = (rating?['ratingAverage'] as num?)?.toDouble() ?? 0;
            if (count <= 0) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.md,
                  vertical: Space.sm + 2,
                ),
                decoration: BoxDecoration(
                  color: c.accent(50),
                  borderRadius: BorderRadius.circular(Radii.lg),
                  border: Border.all(color: c.accent(200)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.star_rounded, size: 20, color: c.accent(500)),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: AppText(
                        'Your Caregiver Rating: ${avg.toStringAsFixed(1)} ★ ($count ${count == 1 ? 'review' : 'reviews'})',
                        variant: TypeVariant.small,
                        weight: AppFontWeight.extrabold,
                        color: c.accent(700),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: Space.xl),
          Entrance(
            delay: const Duration(milliseconds: 60),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader('CARE & SERVICES'),
                _MenuGroup(children: [
                  _MenuRow(
                      icon: LucideIcons.users,
                      iconTone: IconTone.blue,
                      label: t('p4CustomerB.account.patients'),
                      onTap: () => context.push('/customer/patients')),
                  _MenuRow(
                      icon: LucideIcons.mapPin,
                      iconTone: IconTone.violet,
                      label: t('p4CustomerB.account.addresses'),
                      onTap: () => context.push('/customer/addresses')),
                  _MenuRow(
                      icon: LucideIcons.wallet,
                      iconTone: IconTone.emerald,
                      label: t('p4CustomerB.account.payments'),
                      onTap: () => context.push('/customer/payments')),
                  _MenuRow(
                      icon: LucideIcons.gavel,
                      iconTone: IconTone.amber,
                      label: t('p4CustomerB.account.disputes'),
                      onTap: () => context.push('/customer/disputes')),
                ]),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 85),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader('ALERTS'),
                _MenuGroup(children: [
                  _MenuRow(
                      icon: LucideIcons.bell,
                      iconTone: IconTone.amber,
                      label: t('p4CustomerB.notifications.title'),
                      onTap: () => context.push('/customer/notifications')),
                ]),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 110),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader('PREFERENCES'),
                _MenuGroup(children: [
                  _MenuRow(
                      icon: LucideIcons.user,
                      iconTone: IconTone.violet,
                      label: t('p4CustomerB.account.editProfile'),
                      onTap: () => context.push('/customer/edit-profile')),
                  _MenuRow(
                      icon: LucideIcons.bellRing,
                      iconTone: IconTone.amber,
                      label: t('p4CgVisit.prefs.notifTitle'),
                      onTap: () => context.push('/settings/notifications')),
                  _MenuRow(
                      icon: LucideIcons.settings,
                      iconTone: IconTone.slate,
                      label: t('p4CustomerB.account.settings'),
                      onTap: () => context.push('/settings')),
                ]),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
          Entrance(
            delay: const Duration(milliseconds: 160),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionHeader('SUPPORT'),
                _MenuGroup(children: [
                  _MenuRow(
                      icon: LucideIcons.circleHelp,
                      iconTone: IconTone.blue,
                      label: t('p4CustomerB.account.help'),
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
                    label: t('p4CustomerB.account.signOut'),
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

/// One settings row: mint icon chip, bold label, optional trailing value,
/// chevron. [tone] turns the row destructive (icon + label in danger, no
/// chevron) — used for sign out.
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.sm),
      child: AppText(
        text,
        variant: TypeVariant.caption,
        weight: AppFontWeight.extrabold,
        color: context.care.textMuted,
      ),
    );
  }
}
