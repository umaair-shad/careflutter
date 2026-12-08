import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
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

    // The call surface is a fixed dark teal in both themes. Force light system
    // icons over it, otherwise the status bar (battery/time) and the notch area
    // inherit the light-theme dark icons and disappear into the green.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Color(0xFF123E3A),
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarDividerColor: Colors.transparent,
      ),
      child: Material(
        color: Colors.transparent,
        child: Container(
          color: state.video
              ? const Color(0xFF0A1413)
              : CareColors.brandFixed(900),
          child: state.video
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    if (state.hasRemoteVideo && !state.remoteCameraOff)
                      RTCVideoView(
                        notifier.remoteRenderer,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      )
                    else
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Avatar(
                              name: name,
                              photoUrl: state.peerPhotoUrl,
                              size: 112,
                              onDark: true,
                              initialsVariant: TypeVariant.display,
                            ),
                            const SizedBox(height: Space.lg),
                            AppText(
                              name,
                              variant: TypeVariant.h2,
                              weight: AppFontWeight.bold,
                              color: const Color(0xFFFFFFFF),
                              align: TextAlign.center,
                            ),
                            const SizedBox(height: Space.sm),
                            _StatusLine(state: state, t: t),
                          ],
                        ),
                      ),
                    // Top gradient + peer name & timer
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(
                            Space.lg, Space.md, Space.lg, Space.xl),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xAA000000), Color(0x00000000)],
                          ),
                        ),
                        child: SafeArea(
                          bottom: false,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AppText(
                                      name,
                                      variant: TypeVariant.title,
                                      weight: AppFontWeight.bold,
                                      color: Colors.white,
                                    ),
                                    if (state.hasRemoteVideo)
                                      _StatusLine(state: state, t: t),
                                  ],
                                ),
                              ),
                              if (state.hasLocalVideo && !state.cameraOff)
                                ClipRRect(
                                  borderRadius:
                                      BorderRadius.circular(Radii.card),
                                  child: Container(
                                    width: 104,
                                    height: 144,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF142423),
                                      border: Border.all(
                                        color: const Color(0x55FFFFFF),
                                        width: 1.5,
                                      ),
                                      borderRadius:
                                          BorderRadius.circular(Radii.card),
                                    ),
                                    child: RTCVideoView(
                                      notifier.localRenderer,
                                      mirror: true,
                                      objectFit: RTCVideoViewObjectFit
                                          .RTCVideoViewObjectFitCover,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Bottom gradient + video controls
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(
                            Space.xl, Space.xl, Space.xl, Space.xl),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Color(0xCC000000), Color(0x00000000)],
                          ),
                        ),
                        child: SafeArea(
                          top: false,
                          child: _Controls(
                              state: state, notifier: notifier, t: t),
                        ),
                      ),
                    ),
                  ],
                )
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        Space.xl, Space.xxxl, Space.xl, Space.xl),
                    child: Column(
                      children: [
                        const Spacer(flex: 2),
                        Avatar(
                          name: name,
                          photoUrl: state.peerPhotoUrl,
                          size: 132,
                          onDark: true,
                          initialsVariant: TypeVariant.display,
                        ),
                        const SizedBox(height: Space.xl),
                        AppText(
                          name,
                          variant: TypeVariant.h1,
                          weight: AppFontWeight.bold,
                          color: const Color(0xFFFFFFFF),
                          align: TextAlign.center,
                          maxLines: null,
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
      ),
    );
  }
}

/// Maps a controller [CallEndReason] to localized end-of-call copy.
String _endedLabel(Translate t, CallEndReason? reason) => switch (reason) {
      CallEndReason.declined => t('p4Call.ended.declined'),
      CallEndReason.missed => t('p4Call.ended.missed'),
      CallEndReason.calleeOffline => t('p4Call.ended.calleeOffline'),
      CallEndReason.ringTimeout => t('p4Call.ended.ringTimeout'),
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
    final label = state.reconnecting &&
            (state.phase == CallPhase.active ||
                state.phase == CallPhase.connecting)
        ? t('p4Call.status.reconnecting')
        : switch (state.phase) {
      CallPhase.outgoing => state.ringing
          ? (state.calleeOnline
              ? t('p4Call.status.waitingForAnswer')
              : t('p4Call.status.pushSent'))
          : t('p4Call.status.ringing'),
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
            icon: state.video ? LucideIcons.video : LucideIcons.phone,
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
            if (state.video) ...[
              const SizedBox(width: Space.xl),
              _ToggleAction(
                icon:
                    state.cameraOff ? LucideIcons.videoOff : LucideIcons.video,
                label: state.cameraOff ? 'Cam off' : 'Camera',
                active: state.cameraOff,
                onTap: ended ? null : notifier.toggleCamera,
              ),
              const SizedBox(width: Space.xl),
              _ToggleAction(
                icon: LucideIcons.switchCamera,
                label: 'Flip',
                active: false,
                onTap: ended || state.cameraOff ? null : notifier.switchCamera,
              ),
            ] else ...[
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
