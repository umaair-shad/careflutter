import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
/// the post-login hook — no custom UI in front of them. This widget only shows
/// a plain dialog for the OEM toggles that have no OS prompt. It is rendered
/// inline instead of pushed through [Navigator] because the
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
    // the post-login hook. Only OEM toggles need this explanation dialog.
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
    // tap is the confirmation; the sheet keeps a single action button.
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

    // No handle, step bar or underlines: the real Android permission dialogs
    // handle notifications/battery/location themselves. This plain dialog is
    // only for OEM toggles, which have no OS prompt of their own.
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: PopScope(
            canPop: false,
            child: ColoredBox(
              color: c.scrim,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(Space.xl),
                  child: Dialog(
                    backgroundColor: c.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(Space.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppText(title,
                              variant: TypeVariant.title,
                              weight: AppFontWeight.bold),
                          const SizedBox(height: Space.sm),
                          AppText(body,
                              variant: TypeVariant.body, color: c.textMuted),
                          if (settingsOnly) ...[
                            const SizedBox(height: Space.sm),
                            AppText(t('$ns.oemHint'),
                                variant: TypeVariant.small,
                                color: c.textSubtle),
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
