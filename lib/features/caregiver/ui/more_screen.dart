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

/// GET /caregiver/profile — the single source of truth that seeds both
/// work-status toggles (available now / share live location), since each one
/// writes the same server flag (`acceptingImmediate`).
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
            child: _WorkStatusGroup(),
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

/// The day-to-day work switches, grouped: "available now" (opt in to immediate
/// ASAP requests) and "share live location" (which shares a GPS fix first, so
/// nearby families can book on the spot).
///
/// Both write the same server flag — `PUT /caregiver/available-now` →
/// `acceptingImmediate` — so they share one optimistic override seeded by
/// [cgShareStatusProvider] and can never drift apart.
class _WorkStatusGroup extends ConsumerStatefulWidget {
  const _WorkStatusGroup();

  @override
  ConsumerState<_WorkStatusGroup> createState() => _WorkStatusGroupState();
}

class _WorkStatusGroupState extends ConsumerState<_WorkStatusGroup> {
  bool? _override;
  bool _sharing = false;
  bool _busy = false;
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

  /// Location sharing is purely about the device position: ask for the
  /// permission and push a fix. It deliberately does NOT touch
  /// `acceptingImmediate` — that flag belongs to the emergency toggle above,
  /// so the two switches can no longer contradict each other.
  Future<void> _toggleShareLocation(bool v) async {
    final t = ref.read(translateProvider);
    setState(() {
      _sharing = v;
      _busy = true;
    });
    try {
      if (v) {
        final loc = await ref.read(locationServiceProvider).current();
        if (loc == null) {
          // Permission denied or no fix available — fall back to off.
          if (!mounted) return;
          setState(() => _sharing = false);
          AppToast.show(context, t('p4CgVisit.prefs.shareLocationError'),
              error: true);
          return;
        }
        await ref.read(caregiverApiProvider).updateLocation(loc.lat, loc.lng);
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _sharing = !v);
      AppToast.show(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sharing = !v);
      AppToast.show(context, t('p4CgVisit.prefs.shareLocationError'),
          error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translateProvider);
    final async = ref.watch(cgShareStatusProvider);
    final on = _override ?? async.value ?? false;
    final working = _busy || _togglingNow;
    return _MenuGroup(children: [
      _ToggleRow(
        icon: LucideIcons.zap,
        label: t('p4CaregiverB.availability.availableNow'),
        subtitle: t('p4CaregiverB.availability.availableNowSubtitle'),
        value: on,
        onChanged: working ? null : _toggleNow,
      ),
      _ToggleRow(
        icon: LucideIcons.locateFixed,
        label: t('p4CgVisit.prefs.shareLocationTitle'),
        subtitle: _busy
            ? t('p4CgVisit.prefs.locating')
            : _sharing
                ? t('p4CgVisit.prefs.shareLocationOn')
                : t('p4CgVisit.prefs.shareLocationSubtitle'),
        value: _sharing,
        onChanged: _busy ? null : _toggleShareLocation,
      ),
    ]);
  }
}

/// One switch row: mint icon chip, bold label, muted explanation, switch. On:
/// the row becomes a soft mint panel — the warm "you're live now" state, with
/// no gradient and no second accent colour.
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
      color: value ? c.brand(50) : c.surface,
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
                AppText(label, weight: AppFontWeight.bold, maxLines: 1),
                const SizedBox(height: 2),
                AppText(subtitle,
                    variant: TypeVariant.small,
                    color: c.textMuted,
                    maxLines: 2),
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
