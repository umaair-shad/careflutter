import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../features/auth/state/auth_controller.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_text.dart';
import '../i18n/messages_provider.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';
import '../theme/typography.dart';
import 'location_service.dart';

/// Banking-style gate: once signed in, the app cannot be used while the phone's
/// location services are off. The overlay has no dismiss affordance and back is
/// disabled; it re-checks every time the app resumes from location settings.
class LocationGate extends ConsumerStatefulWidget {
  const LocationGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<LocationGate> createState() => _LocationGateState();
}

class _LocationGateState extends ConsumerState<LocationGate>
    with WidgetsBindingObserver {
  bool _blocked = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (_checking) return;
    final auth = ref.read(authControllerProvider);
    // Never gate splash / welcome / onboarding — only a signed-in session.
    if (auth.booting || auth.role == null) {
      if (_blocked && mounted) setState(() => _blocked = false);
      return;
    }
    _checking = true;
    final enabled = await ref.read(locationServiceProvider).isEnabled();
    _checking = false;
    if (!mounted || enabled == !_blocked) return;
    setState(() => _blocked = !enabled);
  }

  Future<void> _openSettings() async {
    await Geolocator.openLocationSettings();
    // iOS/Android return here without a lifecycle resume in some cases.
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    // Recheck when the session appears or disappears.
    ref.listen(authControllerProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    });

    if (!_blocked || auth.role == null) return widget.child;

    final c = context.care;
    final t = ref.watch(translateProvider);
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: PopScope(
            canPop: false,
            child: Container(
              color: Colors.black.withValues(alpha: 0.72),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(Space.lg),
              child: Card(
                color: c.surface,
                surfaceTintColor: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(Icons.location_off, size: 40, color: c.brand(700)),
                      const SizedBox(height: Space.md),
                      AppText(t('common.locationGate.title'),
                          weight: AppFontWeight.bold,
                          variant: TypeVariant.title,
                          align: TextAlign.center),
                      const SizedBox(height: Space.sm),
                      AppText(t('common.locationGate.message'),
                          color: c.textMuted, align: TextAlign.center),
                      const SizedBox(height: Space.lg),
                      AppButton(
                        label: t('common.locationGate.openSettings'),
                        block: true,
                        onPressed: _openSettings,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
