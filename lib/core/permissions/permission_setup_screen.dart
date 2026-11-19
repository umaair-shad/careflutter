import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_text.dart';
import '../i18n/messages_provider.dart';
import '../theme/app_theme.dart';
import '../theme/spacing.dart';
import '../theme/typography.dart';
import 'permission_setup.dart';

/// inDrive-style, one-thing-at-a-time setup shown right after a real sign-in.
///
/// Runtime permissions are requested straight through Android's own dialog by
/// the post-login hook. This widget is the soft bottom drawer used only for the
/// OEM toggles that have no OS prompt (auto-start, lock-screen, overlay). It is
/// rendered inline instead of pushed through [Navigator] because the
/// `MaterialApp.router` builder sits ABOVE the Navigator here.
///
/// Mounted ABOVE the location gate but BELOW the call overlay: a live call must
/// always be able to take over the screen, even mid-setup.
class PermissionSetupScreen extends ConsumerStatefulWidget {
  const PermissionSetupScreen({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<PermissionSetupScreen> createState() =>
      _PermissionSetupScreenState();
}

class _PermissionSetupScreenState extends ConsumerState<PermissionSetupScreen>
    with WidgetsBindingObserver {
  List<PermissionStep> _steps = const [];
  int _index = 0;
  bool _loading = false;
  bool _busy = false;

  /// An OEM step opens phone settings instead of a runtime dialog. Remember it
  /// so the same button can then act as "Continue" — no extra "Done" button.
  PermissionStep? _openedSettingsStep;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A login can finish during a rebuild, so ref.listen below would miss it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoad());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_recheck());
  }

  void _maybeLoad() {
    if (!ref.read(permissionSetupVisibleProvider)) return;
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    // Runtime permissions were already asked through Android's own dialog by
    // the post-login hook. Only OEM toggles need this drawer.
    final steps =
        (await pendingPermissionSteps(ref)).where(needsCustomPrompt).toList();
    if (!mounted) return;
    _loading = false;
    if (steps.isEmpty) {
      await finishPermissionSetup(ref);
      return;
    }
    setState(() {
      _steps = steps;
      _index = 0;
      _openedSettingsStep = null;
    });
  }

  /// Returning from an OEM settings page often grants the permission without
  /// the app being notified. Drop any step that is no longer pending.
  Future<void> _recheck() async {
    if (!mounted || _steps.isEmpty) return;
    final pending =
        (await pendingPermissionSteps(ref)).where(needsCustomPrompt).toList();
    if (!mounted) return;
    setState(() {
      _steps = _steps.where(pending.contains).toList(growable: false);
      if (_index >= _steps.length) _index = _steps.length;
    });
    if (_index >= _steps.length) await finishPermissionSetup(ref);
  }

  bool _isSettingsOnly(PermissionStep step) =>
      step == PermissionStep.autostart ||
      step == PermissionStep.overlay ||
      step == PermissionStep.callScreen;

  Future<void> _onPrimary() async {
    final step = _steps[_index];
    // The user has already been sent to phone settings for this step. A second
    // tap is the confirmation; the drawer keeps a single action button.
    if (_isSettingsOnly(step) && _openedSettingsStep == step) {
      _advance();
      return;
    }
    setState(() => _busy = true);
    await performPermissionStep(ref, step);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (_isSettingsOnly(step)) _openedSettingsStep = step;
    });
    // A runtime dialog resolves on its own; an OEM page needs a second tap.
    if (!_isSettingsOnly(step)) _advance();
  }

  void _advance() {
    setState(() {
      _index++;
      _busy = false;
      _openedSettingsStep = null;
    });
    if (_index >= _steps.length) unawaited(finishPermissionSetup(ref));
  }

  IconData _iconFor(PermissionStep step) => switch (step) {
        PermissionStep.notifications => LucideIcons.bell,
        PermissionStep.callScreen => LucideIcons.lock,
        PermissionStep.battery => LucideIcons.batteryCharging,
        PermissionStep.autostart => LucideIcons.zap,
        PermissionStep.overlay => LucideIcons.layers,
        PermissionStep.location => LucideIcons.mapPin,
      };

  @override
  Widget build(BuildContext context) {
    final visible = ref.watch(permissionSetupVisibleProvider);
    ref.listen(permissionSetupVisibleProvider, (_, next) {
      if (next == true) _maybeLoad();
    });

    if (!visible || _steps.isEmpty || _index >= _steps.length) {
      return widget.child;
    }

    final c = context.care;
    final t = ref.watch(translateProvider);
    final step = _steps[_index];
    final ns = 'common.permissionSetup';
    final title = t('$ns.${step.name}.title');
    final body = t('$ns.${step.name}.body');
    final settingsOnly = _isSettingsOnly(step);
    final actionLabel = settingsOnly
        ? _openedSettingsStep == step
            ? t('common.actions.continue')
            : t('$ns.openSettings')
        : t('$ns.allow');
    final isAutostart = step == PermissionStep.autostart;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: PopScope(
            canPop: false,
            child: ColoredBox(
              color: c.scrim,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 32, end: 0),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  builder: (context, dy, sheet) => Transform.translate(
                    offset: Offset(0, dy),
                    child: sheet,
                  ),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(24)),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      Space.xl,
                      Space.lg,
                      Space.xl,
                      Space.lg + bottomInset,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: c.primarySoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(_iconFor(step),
                                size: 22, color: c.brand(700)),
                          ),
                          const SizedBox(height: Space.md),
                          AppText(title,
                              variant: TypeVariant.lead,
                              weight: AppFontWeight.extrabold),
                          const SizedBox(height: Space.xs),
                          AppText(
                            t('$ns.step', {
                              'current': '${_index + 1}',
                              'total': '${_steps.length}',
                            }),
                            variant: TypeVariant.small,
                            color: c.textMuted,
                          ),
                          const SizedBox(height: Space.md),
                          AppText(body,
                              variant: TypeVariant.body, color: c.textMuted),
                          if (settingsOnly) ...[
                            const SizedBox(height: Space.md),
                            Container(
                              padding: const EdgeInsets.all(Space.md),
                              decoration: BoxDecoration(
                                color: c.surfaceMuted,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(LucideIcons.info,
                                      size: 16, color: c.textSubtle),
                                  const SizedBox(width: Space.sm),
                                  Expanded(
                                    child: AppText(t('$ns.oemHint'),
                                        variant: TypeVariant.small,
                                        color: c.textSubtle),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: Space.lg),
                          AppButton(
                            label: actionLabel,
                            block: true,
                            loading: _busy,
                            onPressed: _busy ? null : _onPrimary,
                          ),
                          // Auto-start cannot be skipped: without it MIUI will
                          // not wake the app for a closed-app emergency call.
                          if (!isAutostart) ...[
                            const SizedBox(height: Space.xs),
                            Center(
                              child: TextButton(
                                onPressed: _busy ? null : _advance,
                                child: Text(t('$ns.skip'),
                                    style: TextStyle(color: c.textMuted)),
                              ),
                            ),
                          ],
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
