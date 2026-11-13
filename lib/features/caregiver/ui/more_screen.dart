import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/state/auth_controller.dart';
import '../data/caregiver_providers.dart';

/// GET /caregiver/profile — seeds the live-location (accepting-immediate) toggle.
final cgShareStatusProvider = FutureProvider.autoDispose<bool>((ref) async {
  final p = await ref.watch(caregiverApiProvider).getProfile();
  return p.acceptingImmediate;
});

/// Caregiver menu: profile summary, navigation rows, and sign out.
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
    final name = me?.fullName.trim().isNotEmpty == true
        ? me!.fullName
        : t('p4CaregiverB.more.yourProfile');

    return AppScreen(
      title: t('p4CaregiverB.more.title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Entrance(child: _IdentityCard(name: name, phone: me?.phone)),
          const SizedBox(height: Space.lg),
          const Entrance(
            delay: Duration(milliseconds: 50),
            child: _ShareLocationCard(),
          ),
          const SizedBox(height: Space.xl),
          Entrance(
            delay: const Duration(milliseconds: 70),
            child: _MenuGroup(children: [
              _MenuRow(
                  icon: LucideIcons.wallet,
                  label: t('p4CaregiverB.more.earnings'),
                  onTap: () => context.push('/caregiver/earnings')),
              _MenuRow(
                  icon: LucideIcons.calendarClock,
                  label: t('p4CaregiverB.more.availability'),
                  onTap: () => context.push('/caregiver/availability')),
              _MenuRow(
                  icon: LucideIcons.userRound,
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
                  label: t('p4CaregiverB.more.reports'),
                  onTap: () => context.push('/caregiver/reports')),
              _MenuRow(
                  icon: LucideIcons.bell,
                  label: t('p4CaregiverB.more.notifications'),
                  onTap: () => context.push('/caregiver/notifications')),
              _MenuRow(
                  icon: LucideIcons.bellRing,
                  label: t('p4CgVisit.prefs.notifTitle'),
                  onTap: () => context.push('/settings/notifications')),
              _MenuRow(
                  icon: LucideIcons.settings,
                  label: t('p4CaregiverB.more.settings'),
                  onTap: () => context.push('/settings')),
              _MenuRow(
                  icon: LucideIcons.circleHelp,
                  label: t('p4CaregiverB.more.helpSupport'),
                  onTap: () => context.push('/help')),
            ]),
          ),
          const SizedBox(height: Space.xl),
          Entrance(
            delay: const Duration(milliseconds: 180),
            child: _MenuGroup(children: [
              _MenuRow(
                icon: LucideIcons.logOut,
                label: t('p4CaregiverB.more.signOut'),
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

/// Who is signed in — a calm surface card with a mint avatar well.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.name, required this.phone});
  final String name;
  final String? phone;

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
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
            child: Avatar(name: name, size: 56),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(name,
                    variant: TypeVariant.lead,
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A live-location switch: opting in shares a GPS fix and flags the caregiver as
/// accepting immediate (ASAP) requests, so nearby families can book on the spot.
class _ShareLocationCard extends ConsumerStatefulWidget {
  const _ShareLocationCard();

  @override
  ConsumerState<_ShareLocationCard> createState() => _ShareLocationCardState();
}

class _ShareLocationCardState extends ConsumerState<_ShareLocationCard> {
  bool? _override;
  bool _busy = false;

  Future<void> _toggle(bool v) async {
    final t = ref.read(translateProvider);
    setState(() {
      _override = v;
      _busy = true;
    });
    try {
      final api = ref.read(caregiverApiProvider);
      if (v) {
        // Share a fresh fix first so the server can match nearby families.
        final loc = await ref.read(locationServiceProvider).current();
        if (loc != null) await api.updateLocation(loc.lat, loc.lng);
      }
      final res = await api.setAvailableNow(v);
      if (!mounted) return;
      setState(() => _override = res.acceptingImmediate);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _override = !v);
      AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _override = !v);
      AppToast.show(context, t('p4CgVisit.prefs.shareLocationError'),
          error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(cgShareStatusProvider);
    final on = _override ?? async.value ?? false;
    // On: the panel becomes a soft mint surface — the warm "you're visible now"
    // state, with no gradient and no second accent colour.
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: on ? c.brand(50) : c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(color: on ? c.brand(100) : c.border),
        boxShadow: on
            ? null
            : [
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
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? c.brand(100) : c.brand(50),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(LucideIcons.locateFixed, color: c.brand(700), size: 22),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4CgVisit.prefs.shareLocationTitle'),
                    weight: AppFontWeight.bold, maxLines: 1),
                const SizedBox(height: 2),
                AppText(
                    _busy
                        ? t('p4CgVisit.prefs.locating')
                        : on
                            ? t('p4CgVisit.prefs.shareLocationOn')
                            : t('p4CgVisit.prefs.shareLocationSubtitle'),
                    variant: TypeVariant.small,
                    color: c.textMuted),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Switch(
            value: on,
            activeThumbColor: Colors.white,
            activeTrackColor: c.brand(600),
            onChanged: _busy ? null : _toggle,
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

/// One settings row: mint icon chip, bold label, chevron. [tone] turns the
/// row destructive (icon + label in danger) — used for sign out.
class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone,
    this.chevron = true,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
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
            if (chevron)
              Icon(LucideIcons.chevronRight, size: 18, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}
