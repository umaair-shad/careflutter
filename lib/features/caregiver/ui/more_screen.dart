import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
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
          const Entrance(
            delay: Duration(milliseconds: 50),
            child: _ShareLocationCard(),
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
                  icon: LucideIcons.bellRing,
                  tint: c.feedback('info600'),
                  label: t('p4CgVisit.prefs.notifTitle'),
                  onTap: () => context.push('/settings/notifications')),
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
    return PremiumCard(
      gradient: on
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c.accent(500), c.accent(700)],
            )
          : null,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on
                  ? Colors.white.withValues(alpha: 0.22)
                  : c.accent(600).withValues(alpha: c.isDark ? 0.24 : 0.12),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(LucideIcons.locateFixed,
                color: on ? Colors.white : c.accent(600), size: 22),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4CgVisit.prefs.shareLocationTitle'),
                    weight: AppFontWeight.bold,
                    color: on ? Colors.white : c.text),
                const SizedBox(height: 2),
                AppText(
                    _busy
                        ? t('p4CgVisit.prefs.locating')
                        : on
                            ? t('p4CgVisit.prefs.shareLocationOn')
                            : t('p4CgVisit.prefs.shareLocationSubtitle'),
                    variant: TypeVariant.small,
                    color: on ? Colors.white.withValues(alpha: 0.85) : c.textMuted),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Switch(
            value: on,
            activeThumbColor: Colors.white,
            activeTrackColor: Colors.white.withValues(alpha: 0.4),
            onChanged: _busy ? null : _toggle,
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
