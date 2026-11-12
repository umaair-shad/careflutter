import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import '../call_controller.dart';

/// Full-screen audio-call UI shown as a global overlay whenever a call is in any
/// non-idle phase. No video renderers — audio routes automatically through the
/// WebRTC audio track; this is just the controls + presence surface.
///
/// Colours are fixed to the teal brand chrome (it's an immersive dark surface in
/// both themes), using [CareColors] fixed scales so it reads the same regardless
/// of the active light/dark scheme.
class CallScreen extends ConsumerWidget {
  const CallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(callControllerProvider);
    final notifier = ref.read(callControllerProvider.notifier);
    final t = ref.watch(translateProvider);

    final name = (state.peerName?.trim().isNotEmpty ?? false)
        ? state.peerName!.trim()
        : 'CareSaath';

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              CareColors.brandFixed(800),
              CareColors.brandFixed(950),
            ],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.xl, Space.xxxl, Space.xl, Space.xl),
            child: Column(
              children: [
                const Spacer(flex: 2),
                _Avatar(name: name),
                const SizedBox(height: Space.xl),
                AppText(
                  name,
                  variant: TypeVariant.h1,
                  weight: AppFontWeight.bold,
                  color: const Color(0xFFFFFFFF),
                  align: TextAlign.center,
                  maxLines: 2,
                ),
                const SizedBox(height: Space.md),
                _StatusLine(state: state, t: t),
                const Spacer(flex: 3),
                _Controls(state: state, notifier: notifier, t: t),
                const SizedBox(height: Space.lg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _initials(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    return parts.first.characters.take(2).toString().toUpperCase();
  }
  return (parts.first.characters.first + parts.last.characters.first)
      .toUpperCase();
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 132,
      height: 132,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: CareColors.brandFixed(600),
        border: Border.all(color: const Color(0x33FFFFFF), width: 3),
        boxShadow: [
          BoxShadow(
            color: CareColors.brandFixed(950).withValues(alpha: 0.5),
            blurRadius: 40,
            spreadRadius: 4,
          ),
        ],
      ),
      child: AppText(
        _initials(name),
        variant: TypeVariant.display,
        weight: AppFontWeight.bold,
        color: const Color(0xFFFFFFFF),
      ),
    );
  }
}

/// Maps a controller [CallEndReason] to localized end-of-call copy.
String _endedLabel(Translate t, CallEndReason? reason) => switch (reason) {
      CallEndReason.declined => t('p4Call.ended.declined'),
      CallEndReason.missed => t('p4Call.ended.missed'),
      CallEndReason.failed => t('p4Call.ended.failed'),
      CallEndReason.micPermission => t('p4Call.ended.micPermission'),
      CallEndReason.ended || null => t('p4Call.ended.ended'),
    };

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.state, required this.t});
  final CallState state;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final label = switch (state.phase) {
      CallPhase.outgoing => t('p4Call.status.ringing'),
      CallPhase.incoming => t('p4Call.status.incoming'),
      CallPhase.connecting => t('p4Call.status.connecting'),
      CallPhase.active => state.elapsedLabel,
      CallPhase.ended => _endedLabel(t, state.endReason),
      CallPhase.idle => '',
    };

    return AppText(
      label,
      variant: state.phase == CallPhase.active
          ? TypeVariant.title
          : TypeVariant.body,
      weight: AppFontWeight.semibold,
      color: const Color(0xCCFFFFFF),
      numeric: state.phase == CallPhase.active,
      align: TextAlign.center,
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.state, required this.notifier, required this.t});
  final CallState state;
  final CallController notifier;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    // Incoming: Decline (red) + Accept (green).
    if (state.phase == CallPhase.incoming) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _RoundAction(
            icon: LucideIcons.phoneOff,
            label: t('p4Call.actions.decline'),
            color: const Color(0xFFDC2626),
            onTap: notifier.reject,
          ),
          _RoundAction(
            icon: LucideIcons.phone,
            label: t('p4Call.actions.accept'),
            color: const Color(0xFF15803D),
            onTap: notifier.accept,
          ),
        ],
      );
    }

    final ended = state.phase == CallPhase.ended;

    // Outgoing / connecting / active / ended: mute, speaker, end.
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _ToggleAction(
              icon: state.muted ? LucideIcons.micOff : LucideIcons.mic,
              label: state.muted
                  ? t('p4Call.actions.unmute')
                  : t('p4Call.actions.mute'),
              active: state.muted,
              onTap: ended ? null : notifier.toggleMute,
            ),
            const SizedBox(width: Space.xxxl),
            _ToggleAction(
              icon: state.speakerOn
                  ? LucideIcons.volume2
                  : LucideIcons.volume1,
              label: t('p4Call.actions.speaker'),
              active: state.speakerOn,
              onTap: ended ? null : notifier.toggleSpeaker,
            ),
          ],
        ),
        const SizedBox(height: Space.xxxl),
        _RoundAction(
          icon: LucideIcons.phoneOff,
          label: ended ? '' : t('p4Call.actions.end'),
          color: const Color(0xFFDC2626),
          onTap: ended ? null : notifier.hangUp,
        ),
      ],
    );
  }
}

/// A large circular call action (accept / decline / end).
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: onTap == null ? 0.5 : 1,
          child: Material(
            color: color,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 68,
                height: 68,
                child: Icon(icon, color: const Color(0xFFFFFFFF), size: 28),
              ),
            ),
          ),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          AppText(label,
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: const Color(0xCCFFFFFF)),
        ],
      ],
    );
  }
}

/// A secondary in-call toggle (mute / speaker) that fills when enabled.
class _ToggleAction extends StatelessWidget {
  const _ToggleAction({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? CareColors.brandFixed(900) : const Color(0xFFFFFFFF);
    final bg = active ? const Color(0xFFFFFFFF) : const Color(0x1FFFFFFF);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Opacity(
          opacity: onTap == null ? 0.5 : 1,
          child: Material(
            color: bg,
            shape: CircleBorder(
              side: BorderSide(color: const Color(0x33FFFFFF)),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 60,
                height: 60,
                child: Icon(icon, color: fg, size: 24),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.sm),
        AppText(label,
            variant: TypeVariant.caption,
            weight: AppFontWeight.semibold,
            color: const Color(0xCCFFFFFF)),
      ],
    );
  }
}
