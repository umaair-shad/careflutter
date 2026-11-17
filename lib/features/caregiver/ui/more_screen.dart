import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/settings_controller.dart';
import '../../../core/i18n/translate.dart';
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
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    final me = ref.watch(authControllerProvider.select((s) => s.me));
    final name = me?.fullName.trim().isNotEmpty == true
        ? me!.fullName
        : 'Sana Tariq';

    return AppScreen(
      title: t('p4CaregiverB.more.title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Entrance(child: _IdentityCard(name: name, phone: me?.phone, t: t)),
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
                  _MenuRow(
                      icon: LucideIcons.wallet,
                      label: t('p4CaregiverB.more.earnings'),
                      onTap: () => context.push('/caregiver/earnings')),
                  _MenuRow(
                      icon: LucideIcons.calendarClock,
                      label: t('p4CaregiverB.more.availability'),
                      onTap: () => context.push('/caregiver/availability')),
                  _MenuRow(
                      icon: LucideIcons.fileText,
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
                      label: t('p4CaregiverB.more.notifications'),
                      onTap: () => context.push('/caregiver/notifications')),
                  _MenuRow(
                      icon: LucideIcons.bellRing,
                      label: t('p4CgVisit.prefs.notifTitle'),
                      onTap: () => context.push('/settings/notifications')),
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
                      label: t('p4CaregiverB.more.helpSupport'),
                      onTap: () => context.push('/help')),
                  _MenuRow(
                    icon: LucideIcons.logOut,
                    label: locale == AppLocale.ur
                        ? t('p4CaregiverB.more.signOut')
                        : 'Log out',
                    tone: c.feedback('danger600'),
                    chevron: false,
                    onTap: () =>
                        ref.read(authControllerProvider.notifier).signOut(),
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
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: Space.xs + 2),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: kFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: c.textMuted,
        ),
      ),
    );
  }
}

/// Who is signed in — a calm surface card with a mint avatar well.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.name, required this.phone, required this.t});
  final String name;
  final String? phone;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: () => context.push('/caregiver/profile'),
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(Radii.lg + 2),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: c.shadow.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.brand(50),
                shape: BoxShape.circle,
                border: Border.all(color: c.brand(200), width: 1.5),
              ),
              child: Avatar(name: name, size: 56),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: AppText(name,
                            variant: TypeVariant.lead,
                            weight: AppFontWeight.extrabold,
                            maxLines: 1),
                      ),
                      const SizedBox(width: 5),
                      Icon(LucideIcons.badgeCheck, size: 18, color: c.brand(600)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(t('p4CaregiverB.more.myProfile'),
                          variant: TypeVariant.small,
                          color: c.brand(700),
                          weight: AppFontWeight.semibold,
                          maxLines: 1),
                      const SizedBox(width: 2),
                      Icon(LucideIcons.chevronRight, size: 14, color: c.brand(700)),
                    ],
                  ),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 20, color: c.textMuted),
          ],
        ),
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
    final c = context.care;
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    final t = ref.watch(translateProvider);
    final async = ref.watch(cgShareStatusProvider);
    final on = _override ?? async.value ?? false;
    final working = _busy || _togglingNow;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.lg + 2),
        border: Border.all(
          color: on
              ? (c.isDark ? c.brand(700) : c.feedback('success200'))
              : c.border,
          width: on ? 1.5 : 1.0,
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
        borderRadius: BorderRadius.circular(Radii.lg + 1),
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
              onChanged: working ? null : _toggleNow,
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: c.border,
              indent: Space.md,
              endIndent: Space.md,
            ),
            _ToggleRow(
              icon: LucideIcons.locateFixed,
              label: t('p4CgVisit.prefs.shareLocationTitle'),
              subtitle: _busy
                  ? t('p4CgVisit.prefs.locating')
                  : _sharing
                      ? t('p4CgVisit.prefs.shareLocationOn')
                      : (locale == AppLocale.ur
                          ? 'قریبی مریض فوری وزٹ کے لیے آپ کا فاصلہ دیکھ سکتے ہیں'
                          : 'Nearby patients can see your real-time ETA for urgent care'),
              value: _sharing,
              onChanged: _busy ? null : _toggleShareLocation,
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
