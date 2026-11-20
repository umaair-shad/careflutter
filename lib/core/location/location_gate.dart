import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../features/auth/state/auth_controller.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_text.dart';
import '../i18n/messages_provider.dart';
import '../permissions/permission_setup.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';
import '../theme/typography.dart';
import 'location_service.dart';

/// Banking-style gate: once signed in, the app cannot be used while the phone's
/// location services are off. The overlay has no dismiss affordance and back is
/// disabled; it re-checks automatically every time the app resumes from settings.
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
  bool _requesting = false;
  bool _autoPrompted = false;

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
      _autoPrompted = false;
      if (_blocked && mounted) setState(() => _blocked = false);
      return;
    }
    _checking = true;
    final enabled = await ref.read(locationServiceProvider).isEnabled();
    _checking = false;
    if (!mounted) return;
    if (enabled) {
      _autoPrompted = false;
      if (_blocked) setState(() => _blocked = false);
      return;
    }
    if (!_blocked) {
      setState(() => _blocked = true);
    }
    _maybeAutoPromptNativeDialog();
  }

  /// Automatically triggers the native Android "Turn on location" dialog once
  /// when the gate appears (and the permission checklist isn't covering us).
  void _maybeAutoPromptNativeDialog() {
    if (_autoPrompted || _requesting) return;
    if (ref.read(permissionSetupVisibleProvider)) return;
    _autoPrompted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_blocked) return;
      _promptNativeLocation(fallbackToSettings: false);
    });
  }

  Future<void> _promptNativeLocation({required bool fallbackToSettings}) async {
    if (_requesting) return;
    setState(() => _requesting = true);
    try {
      final outcome =
          await ref.read(locationServiceProvider).requestEnableService();
      if (!mounted) return;
      if (outcome == LocationEnableOutcome.enabled) {
        await _check();
        return;
      }
      // Fall back to OS location settings when the user explicitly tapped the
      // button and the native dialog isn't supported (e.g. iOS / non-GMS) or
      // was dismissed.
      if (fallbackToSettings && outcome == LocationEnableOutcome.unavailable) {
        await Geolocator.openLocationSettings();
      }
      await _check();
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Future<void> _onButtonPressed() async {
    await _promptNativeLocation(fallbackToSettings: true);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    // Recheck when the session appears or disappears.
    ref.listen(authControllerProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    });
    // If permission setup just finished while GPS is still off, trigger the
    // native location dialog now so it doesn't collide with the checklist.
    ref.listen(permissionSetupVisibleProvider, (prev, next) {
      if (prev == true && next == false && _blocked) {
        _maybeAutoPromptNativeDialog();
      }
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
            child: Material(
              color: c.scrim,
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xl),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 380),
                      padding: const EdgeInsets.all(Space.xl),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: c.border),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 56,
                              height: 56,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: c.brand(50),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(
                                LucideIcons.mapPinOff,
                                size: 26,
                                color: c.brand(700),
                              ),
                            ),
                          ),
                          const SizedBox(height: Space.md),
                          AppText(
                            t('common.locationGate.title'),
                            weight: AppFontWeight.extrabold,
                            variant: TypeVariant.lead,
                            align: TextAlign.center,
                          ),
                          const SizedBox(height: Space.xs),
                          AppText(
                            t('common.locationGate.message'),
                            variant: TypeVariant.body,
                            color: c.textMuted,
                            align: TextAlign.center,
                          ),
                          const SizedBox(height: Space.lg),
                          AppButton(
                            label: t('common.locationGate.openSettings'),
                            block: true,
                            loading: _requesting,
                            onPressed: _requesting ? null : _onButtonPressed,
                          ),
                        ],
                      ),
                    ),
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
