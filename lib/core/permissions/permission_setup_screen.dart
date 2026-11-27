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

/// Clean, full-screen Permission Readiness Checklist shown only when one or more
/// permissions still need user action after the native OS dialogs run (or when
/// opened manually from Settings).
///
/// Key UX guarantees:
///  * Runtime permissions trigger Android/iOS's real native dialog directly.
///  * Settings-only permissions (`callScreen`, `overlay`) open the exact OS
///    settings screen and **automatically verify** on `AppLifecycleState.resumed`,
///    flipping to a green "Allowed" badge without any fake "Continue" button.
///  * Mounted ABOVE [LocationGate] and BELOW the call overlay so an incoming
///    emergency call can always take over the screen.
class PermissionSetupScreen extends ConsumerStatefulWidget {
  const PermissionSetupScreen({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<PermissionSetupScreen> createState() =>
      _PermissionSetupScreenState();
}

class _PermissionSetupScreenState extends ConsumerState<PermissionSetupScreen>
    with WidgetsBindingObserver {
  /// Ordered list of steps displayed in this session. Keeping the initial list
  /// intact lets granted items turn green in place instead of vanishing.
  List<PermissionStep> _trackedSteps = const [];
  Map<PermissionStep, PermissionItemStatus> _statuses = const {};
  bool _loading = false;
  PermissionStep? _busyStep;
  bool _awaitingAutostartReturn = false;
  Timer? _autoFinishTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoad());
  }

  @override
  void dispose() {
    _autoFinishTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!ref.read(permissionSetupVisibleProvider)) return;
    unawaited(_onResumed());
  }

  void _maybeLoad() {
    if (!ref.read(permissionSetupVisibleProvider)) return;
    unawaited(_load(initial: true));
  }

  Future<void> _onResumed() async {
    if (_awaitingAutostartReturn) {
      _awaitingAutostartReturn = false;
      await markAutostartReviewed(ref);
    }
    await _load(initial: false);
  }

  Future<void> _load({required bool initial}) async {
    if (_loading) return;
    _loading = true;
    try {
      final allItems = await checkAllPermissionItems(ref);
      if (!mounted) return;

      final liveMap = <PermissionStep, PermissionItemStatus>{
        for (final item in allItems) item.step: item.status,
      };

      // When opening fresh: show all applicable steps if everything is already
      // ready (e.g. opened from Settings), otherwise show all applicable steps
      // so the user sees a complete, transparent readiness overview.
      final steps = initial || _trackedSteps.isEmpty
          ? allItems.map((i) => i.step).toList(growable: false)
          : _trackedSteps;

      // For OS-verifiable steps that disappeared from `allItems` because they
      // are now granted (e.g. callScreen, overlay), mark them as granted.
      final resolvedMap = <PermissionStep, PermissionItemStatus>{
        for (final step in steps)
          step: liveMap[step] ?? PermissionItemStatus.granted,
      };

      setState(() {
        _trackedSteps = steps;
        _statuses = resolvedMap;
        _busyStep = null;
      });

      final allReady = steps.isNotEmpty &&
          steps.every((s) => _isReady(resolvedMap[s]));

      // Auto-complete cleanly once every item turns green during post-login
      // setup (not when the user opened this screen manually from Settings).
      if (allReady && !(await isPermissionSetupDone(ref))) {
        _autoFinishTimer?.cancel();
        _autoFinishTimer = Timer(const Duration(milliseconds: 550), () {
          if (mounted && ref.read(permissionSetupVisibleProvider)) {
            unawaited(finishPermissionSetup(ref));
          }
        });
      }
    } finally {
      _loading = false;
    }
  }

  bool _isReady(PermissionItemStatus? status) =>
      status == PermissionItemStatus.granted ||
      status == PermissionItemStatus.reviewed;

  Future<void> _handleStepTap(PermissionStep step) async {
    if (_busyStep != null) return;
    setState(() => _busyStep = step);
    if (step == PermissionStep.autostart) {
      _awaitingAutostartReturn = true;
    }
    await performPermissionStep(ref, step);
    if (!mounted) return;
    setState(() => _busyStep = null);
    // Native dialogs resolve right here; re-check immediately so the row turns
    // green without waiting for a resume event.
    if (isNativeDialogStep(step)) {
      await _load(initial: false);
    }
  }

  Future<void> _handlePrimaryAction() async {
    final nextPending = _trackedSteps.cast<PermissionStep?>().firstWhere(
          (s) => s != null && !_isReady(_statuses[s]),
          orElse: () => null,
        );
    if (nextPending != null) {
      await _handleStepTap(nextPending);
      return;
    }
    _autoFinishTimer?.cancel();
    await finishPermissionSetup(ref);
  }

  Future<void> _handleDismiss() async {
    _autoFinishTimer?.cancel();
    await finishPermissionSetup(ref);
  }

  IconData _iconFor(PermissionStep step) => switch (step) {
        PermissionStep.notifications => LucideIcons.bellRing,
        PermissionStep.location => LucideIcons.mapPin,
        PermissionStep.microphone => LucideIcons.mic,
        PermissionStep.battery => LucideIcons.batteryCharging,
        PermissionStep.callScreen => LucideIcons.phoneIncoming,
        PermissionStep.overlay => LucideIcons.layers,
        PermissionStep.autostart => LucideIcons.zap,
      };

  @override
  Widget build(BuildContext context) {
    final visible = ref.watch(permissionSetupVisibleProvider);
    ref.listen(permissionSetupVisibleProvider, (prev, next) {
      if (next == true && prev != true) {
        _trackedSteps = const [];
        _statuses = const {};
        _maybeLoad();
      }
    });

    if (!visible) return widget.child;

    final c = context.care;
    final t = ref.watch(translateProvider);
    const ns = 'common.permissionSetup';

    final total = _trackedSteps.length;
    final readyCount =
        _trackedSteps.where((s) => _isReady(_statuses[s])).length;
    final allReady = total > 0 && readyCount == total;
    final progress = total == 0 ? 0.0 : readyCount / total;
    final nextPending = _trackedSteps.cast<PermissionStep?>().firstWhere(
          (s) => s != null && !_isReady(_statuses[s]),
          orElse: () => null,
        );

    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) {
                unawaited(finishPermissionSetup(ref));
              }
            },
            child: Material(
              color: c.bg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      Space.xl,
                      topInset + Space.md,
                      Space.xl,
                      Space.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(Radii.pill),
                              onTap: () => unawaited(finishPermissionSetup(ref)),
                              child: Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: c.surface,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: c.border),
                                ),
                                child: Icon(LucideIcons.arrowLeft,
                                    size: 18, color: c.text),
                              ),
                            ),
                            const SizedBox(width: Space.sm),
                            Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: allReady
                                    ? c.feedback('success50')
                                    : c.brand(50),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                allReady
                                    ? LucideIcons.shieldCheck
                                    : LucideIcons.shieldAlert,
                                size: 22,
                                color: allReady
                                    ? c.feedback('success600')
                                    : c.brand(700),
                              ),
                            ),
                            const Spacer(),
                            if (total > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Space.md,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: allReady
                                      ? c.feedback('success50')
                                      : c.surface,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: allReady
                                        ? c.feedback('success200')
                                        : c.border,
                                  ),
                                ),
                                child: AppText(
                                  t('$ns.readyProgress', {
                                    'ready': '$readyCount',
                                    'total': '$total',
                                  }),
                                  variant: TypeVariant.small,
                                  weight: AppFontWeight.bold,
                                  color: allReady
                                      ? c.feedback('success700')
                                      : c.textMuted,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: Space.md),
                        AppText(
                          allReady
                              ? t('$ns.allSetTitle')
                              : t('$ns.headerTitle'),
                          variant: TypeVariant.title,
                          weight: AppFontWeight.extrabold,
                        ),
                        const SizedBox(height: Space.xs),
                        AppText(
                          allReady
                              ? t('$ns.allSetBody')
                              : t('$ns.headerBody'),
                          variant: TypeVariant.body,
                          color: c.textMuted,
                        ),
                        if (total > 0) ...[
                          const SizedBox(height: Space.md),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(end: progress),
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, _) =>
                                  LinearProgressIndicator(
                                value: value,
                                minHeight: 6,
                                backgroundColor: c.surfaceMuted,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  allReady
                                      ? c.feedback('success600')
                                      : c.brand(600),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Scrollable grouped checklist
                  Expanded(
                    child: _trackedSteps.isEmpty
                        ? Center(
                            child: CircularProgressIndicator(
                              color: c.brand(600),
                              strokeWidth: 2.5,
                            ),
                          )
                        : SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(
                              Space.xl,
                              Space.xs,
                              Space.xl,
                              Space.lg,
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius:
                                    BorderRadius.circular(Radii.card),
                                border: Border.all(color: c.border),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (var i = 0;
                                      i < _trackedSteps.length;
                                      i++) ...[
                                    if (i > 0)
                                      Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: c.border,
                                        indent: Space.lg,
                                        endIndent: Space.lg,
                                      ),
                                    _PermissionRow(
                                      icon: _iconFor(_trackedSteps[i]),
                                      title: t(
                                          '$ns.${_trackedSteps[i].name}.title'),
                                      body: t(
                                          '$ns.${_trackedSteps[i].name}.body'),
                                      status: _statuses[_trackedSteps[i]] ??
                                          PermissionItemStatus.pending,
                                      isSettingsOnly:
                                          isSettingsStep(_trackedSteps[i]),
                                      busy: _busyStep == _trackedSteps[i],
                                      allowLabel: t('$ns.allow'),
                                      enableLabel: t('$ns.enable'),
                                      settingsLabel: t('$ns.openSettings'),
                                      allowedLabel: t('$ns.allowed'),
                                      reviewedLabel: t('$ns.reviewed'),
                                      onTap: () =>
                                          _handleStepTap(_trackedSteps[i]),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                  ),

                  // Clean footer
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      Space.xl,
                      Space.md,
                      Space.xl,
                      Space.lg + bottomInset,
                    ),
                    decoration: BoxDecoration(
                      color: c.surface,
                      border: Border(top: BorderSide(color: c.border)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppButton(
                          label: allReady
                              ? t('$ns.continueToApp')
                              : nextPending != null &&
                                      isSettingsStep(nextPending)
                                  ? t('$ns.enableNext', {
                                      'name': t('$ns.${nextPending.name}.title')
                                    })
                                  : t('$ns.allowNext'),
                          block: true,
                          loading: _busyStep != null,
                          onPressed:
                              _busyStep != null ? null : _handlePrimaryAction,
                        ),
                        if (!allReady) ...[
                          const SizedBox(height: Space.xs),
                          Center(
                            child: TextButton(
                              onPressed:
                                  _busyStep != null ? null : _handleDismiss,
                              child: Text(
                                t('$ns.skip'),
                                style: TextStyle(color: c.textMuted),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.body,
    required this.status,
    required this.isSettingsOnly,
    required this.busy,
    required this.allowLabel,
    required this.enableLabel,
    required this.settingsLabel,
    required this.allowedLabel,
    required this.reviewedLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final PermissionItemStatus status;
  final bool isSettingsOnly;
  final bool busy;
  final String allowLabel;
  final String enableLabel;
  final String settingsLabel;
  final String allowedLabel;
  final String reviewedLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final isGranted = status == PermissionItemStatus.granted;
    final isReviewed = status == PermissionItemStatus.reviewed;
    final isReady = isGranted || isReviewed;
    final canTap = !busy && !isGranted;

    final pillLabel = switch (status) {
      PermissionItemStatus.granted => allowedLabel,
      PermissionItemStatus.reviewed => reviewedLabel,
      PermissionItemStatus.permanentlyDenied => settingsLabel,
      PermissionItemStatus.pending => isSettingsOnly ? enableLabel : allowLabel,
    };

    return InkWell(
      onTap: canTap ? onTap : null,
      borderRadius: BorderRadius.circular(Radii.card),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isReady ? c.feedback('success50') : c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(
                isReady ? LucideIcons.check : icon,
                size: 20,
                color: isReady ? c.feedback('success600') : c.brand(700),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(
                    title,
                    variant: TypeVariant.body,
                    weight: AppFontWeight.bold,
                    color: isGranted ? c.textMuted : c.text,
                  ),
                  const SizedBox(height: 2),
                  _PermissionBodyText(text: body),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            if (busy)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: c.brand(600),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isReady ? c.feedback('success50') : c.brand(50),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isReady ? c.feedback('success200') : c.brand(200),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isReady) ...[
                      Icon(
                        LucideIcons.check,
                        size: 13,
                        color: c.feedback('success700'),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      pillLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color:
                            isReady ? c.feedback('success700') : c.brand(700),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Renders a permission row's body copy, automatically bolding single-quoted
/// OS setting names (e.g. 'Show on lock screen', 'Display pop-up windows in
/// background') so users immediately spot which toggles to turn ON.
class _PermissionBodyText extends StatelessWidget {
  const _PermissionBodyText({required this.text});

  final String text;

  static final _quoted = RegExp(r"'([^']+)'");

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final matches = _quoted.allMatches(text).toList();
    if (matches.isEmpty) {
      return AppText(
        text,
        variant: TypeVariant.small,
        color: c.textMuted,
      );
    }

    final baseStyle = TextStyle(
      fontFamily: kFontFamily,
      fontSize: 13,
      height: 1.38,
      color: c.textMuted,
    );
    final boldStyle = baseStyle.copyWith(
      fontWeight: FontWeight.w700,
      color: c.text,
    );

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, m.start)));
      }
      spans.add(TextSpan(text: m.group(1), style: boldStyle));
      cursor = m.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }

    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}
