import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../features/auth/state/auth_controller.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_text.dart';
import '../i18n/messages_provider.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';
import '../theme/typography.dart';
import 'app_lock_controller.dart';

/// Full-screen biometric lock gate that shields user data, visits, and messages
/// when App Lock is enabled in Settings.
///
/// Automatically triggers the native OS biometric prompt on cold start and on
/// resume from background (after the grace period). Sits below `_CallOverlayHost`
/// so an incoming emergency call can always be answered immediately.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  bool _hasAutoPrompted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoPrompt());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final notifier = ref.read(appLockProvider.notifier);
    final auth = ref.read(authControllerProvider);
    final hasSession = auth.role != null && !auth.booting;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      notifier.recordPaused();
    } else if (state == AppLifecycleState.resumed) {
      notifier.handleResumed(hasActiveSession: hasSession);
      _hasAutoPrompted = false;
      _maybeAutoPrompt();
    }
  }

  void _maybeAutoPrompt() {
    if (!mounted || _hasAutoPrompted) return;
    final lockState = ref.read(appLockProvider);
    final auth = ref.read(authControllerProvider);

    if (auth.booting || auth.role == null) return;
    if (!lockState.isEnabled || !lockState.isLocked) return;

    _hasAutoPrompted = true;
    _promptUnlock();
  }

  Future<void> _promptUnlock() async {
    final t = ref.read(translateProvider);
    final reason = t('common.appLock.authReason');
    await ref.read(appLockProvider.notifier).unlock(localizedReason: reason);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final lockState = ref.watch(appLockProvider);

    // Watch auth changes: reset lock state on sign out.
    ref.listen(authControllerProvider.select((s) => s.role), (prev, next) {
      if (next == null) {
        ref.read(appLockProvider.notifier).resetOnSignOut();
      } else if (prev == null && next != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _hasAutoPrompted = false;
          _maybeAutoPrompt();
        });
      }
    });

    final shouldLock = !auth.booting &&
        auth.role != null &&
        lockState.isEnabled &&
        lockState.isLocked;

    if (!shouldLock) return widget.child;

    final c = context.care;
    final t = ref.watch(translateProvider);
    const ns = 'common.appLock';

    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: PopScope(
            canPop: false,
            child: Material(
              color: c.bg,
              child: SafeArea(
                top: false,
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    Space.xl,
                    topInset + Space.xxl,
                    Space.xl,
                    bottomInset + Space.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),

                      // Branded lock emblem
                      Center(
                        child: Container(
                          width: 80,
                          height: 80,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.brand(50),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: c.brand(200)),
                          ),
                          child: Icon(
                            lockState.hasFace
                                ? LucideIcons.scanFace
                                : LucideIcons.fingerprint,
                            size: 42,
                            color: c.brand(700),
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.xl),

                      // Title
                      AppText(
                        t('$ns.title'),
                        variant: TypeVariant.title,
                        weight: AppFontWeight.extrabold,
                        align: TextAlign.center,
                      ),
                      const SizedBox(height: Space.sm),

                      // Description
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Space.md),
                        child: AppText(
                          t('$ns.message'),
                          variant: TypeVariant.body,
                          color: c.textMuted,
                          align: TextAlign.center,
                        ),
                      ),

                      const Spacer(),

                      // Primary action button
                      AppButton(
                        label: t('$ns.unlockButton'),
                        icon: lockState.hasFace
                            ? LucideIcons.scanFace
                            : LucideIcons.fingerprint,
                        block: true,
                        loading: lockState.isAuthenticating,
                        onPressed:
                            lockState.isAuthenticating ? null : _promptUnlock,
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
