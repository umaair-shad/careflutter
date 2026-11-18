import 'dart:async';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/care_colors.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/toast.dart';
import '../data/chat_api.dart';
import '../data/voice_recorder.dart';
import '../domain/chat_models.dart';
import 'chat_media.dart';

/// Anything shorter than this is a mis-tap, not a message.
const _minVoice = Duration(milliseconds: 900);

/// How far the finger has to travel toward the start edge to arm the discard.
const double _cancelSlide = 72;

enum _RecMode {
  /// Not recording.
  idle,

  /// Recording while the finger stays on the mic (release sends).
  holding,

  /// Recording hands-free after a tap (tap again to send).
  locked,
}

/// The pinned composer: a pill carrying the emoji picker, the text field and
/// the attachment action, with a round teal send button — or a mic button when
/// there is nothing typed — beside it.
///
/// Also owns the two panels that live under the row: the emoji keyboard and
/// the voice-note recorder.
class ChatComposer extends ConsumerStatefulWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.sending,
    required this.readOnly,
    required this.replyTo,
    required this.onChanged,
    required this.onAttach,
    required this.onSend,
    required this.onCancelReply,
    required this.onVoice,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// False while the thread cannot accept a new message (no active booking, or
  /// a text send is in flight).
  final bool enabled;
  final bool sending;

  /// True once we know the relationship is read-only.
  final bool readOnly;
  final ChatMessage? replyTo;
  final ValueChanged<String> onChanged;
  final VoidCallback onAttach;
  final VoidCallback onSend;
  final VoidCallback onCancelReply;

  /// A finished voice note, ready to upload.
  final ValueChanged<PickedMedia> onVoice;

  @override
  ConsumerState<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends ConsumerState<ChatComposer> {
  bool _emojiOpen = false;
  bool _hasText = false;

  VoiceRecorder? _recorder;
  _RecMode _mode = _RecMode.idle;
  bool _starting = false;
  bool _released = false;
  bool _willCancel = false;
  Duration _elapsed = Duration.zero;
  DateTime? _startedAt;
  Timer? _ticker;

  bool get _recording => _mode != _RecMode.idle;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onText);
    widget.focusNode.addListener(_onFocus);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    widget.controller.removeListener(_onText);
    widget.focusNode.removeListener(_onFocus);
    _recorder?.dispose();
    super.dispose();
  }

  void _onText() {
    final has = widget.controller.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  /// The emoji keyboard and the system keyboard never share the screen.
  void _onFocus() {
    if (widget.focusNode.hasFocus && _emojiOpen) {
      setState(() => _emojiOpen = false);
    }
  }

  void _toggleEmoji() {
    final open = !_emojiOpen;
    if (open) {
      widget.focusNode.unfocus();
    } else {
      widget.focusNode.requestFocus();
    }
    setState(() => _emojiOpen = open);
  }

  // ---- Voice notes ----------------------------------------------------------

  Translate get _t => ref.read(translateProvider);

  void _startTicker() {
    _startedAt = DateTime.now();
    _elapsed = Duration.zero;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final from = _startedAt;
      if (!mounted || from == null) return;
      setState(() => _elapsed = DateTime.now().difference(from));
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
    _startedAt = null;
  }

  /// Requests the microphone and opens a take. Every failure path is explained
  /// to the user and leaves the composer exactly as it was.
  Future<bool> _openTake() async {
    final recorder = _recorder ??= VoiceRecorder();
    final access = await recorder.ensureMic();
    if (!mounted) return false;
    if (access != MicAccess.granted) {
      if (access == MicAccess.blocked) {
        await _micBlockedSheet(recorder);
      } else {
        AppToast.show(context, _t('mobile.chat.micPermission'), error: true);
      }
      return false;
    }
    final ok = await recorder.start();
    if (!mounted) return false;
    if (!ok) {
      AppToast.show(context, _t('mobile.chat.recordFailed'), error: true);
      return false;
    }
    return true;
  }

  Future<void> _micBlockedSheet(VoiceRecorder recorder) async {
    final c = context.care;
    final t = _t;
    await showAppSheet<void>(
      context: context,
      title: t('p4Call.ended.micPermission'),
      subtitle: t('mobile.chat.micPermission'),
      body: (_) => const SizedBox.shrink(),
      actions: (sheetCtx) => Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(sheetCtx),
              child: AppText(t('common.actions.cancel'),
                  weight: AppFontWeight.bold, color: c.primaryText),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(sheetCtx);
                recorder.openSettings();
              },
              child: AppText(t('mobile.settings.title'),
                  weight: AppFontWeight.bold, color: c.onPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _beginHold() async {
    if (_recording || _starting || !widget.enabled) return;
    _released = false;
    _willCancel = false;
    setState(() => _starting = true);
    final ok = await _openTake();
    if (!mounted) return;
    setState(() => _starting = false);
    if (!ok) return;
    if (_released) {
      // The finger was already gone before the mic opened.
      await _recorder?.discard();
      if (mounted) AppToast.show(context, _t('mobile.chat.tooShort'));
      return;
    }
    setState(() => _mode = _RecMode.holding);
    _startTicker();
  }

  void _updateHold(LongPressMoveUpdateDetails d) {
    if (_mode != _RecMode.holding) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final toward = rtl ? d.offsetFromOrigin.dx : -d.offsetFromOrigin.dx;
    final armed = toward > _cancelSlide;
    if (armed != _willCancel) setState(() => _willCancel = armed);
  }

  void _endHold() {
    _released = true;
    if (_mode != _RecMode.holding) return;
    if (_willCancel) {
      _discard();
    } else {
      _finish();
    }
  }

  /// A tap starts a hands-free take, or sends the one already running.
  Future<void> _onMicTap() async {
    if (_mode == _RecMode.locked) {
      await _finish();
      return;
    }
    if (_recording || _starting || !widget.enabled) return;
    _released = false;
    _willCancel = false;
    setState(() => _starting = true);
    final ok = await _openTake();
    if (!mounted) return;
    setState(() => _starting = false);
    if (!ok) return;
    setState(() => _mode = _RecMode.locked);
    _startTicker();
  }

  Future<void> _discard() async {
    _stopTicker();
    setState(() {
      _mode = _RecMode.idle;
      _willCancel = false;
      _elapsed = Duration.zero;
    });
    await _recorder?.discard();
  }

  Future<void> _finish() async {
    if (!_recording) return;
    final elapsed = _elapsed;
    _stopTicker();
    setState(() {
      _mode = _RecMode.idle;
      _willCancel = false;
      _elapsed = Duration.zero;
    });
    if (elapsed < _minVoice) {
      await _recorder?.discard();
      if (mounted) AppToast.show(context, _t('mobile.chat.tooShort'));
      return;
    }
    final media = await _recorder?.stop();
    if (!mounted) return;
    if (media == null) {
      AppToast.show(context, _t('mobile.chat.recordFailed'), error: true);
      return;
    }
    widget.onVoice(media);
  }

  // ---- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);

    if (widget.readOnly) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(LucideIcons.lock, size: 16, color: c.textMuted),
              const SizedBox(width: Space.sm),
              AppText(t('p4Chat.thread.bookingEnded'),
                  variant: TypeVariant.small, color: c.textMuted),
            ],
          ),
        ),
      );
    }

    final showSend = _hasText || widget.sending;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.replyTo != null && !_recording)
              _ReplyChip(widget.replyTo!, onCancel: widget.onCancelReply, t: t),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Space.md, Space.sm, Space.md, Space.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _recording
                        ? _RecordingStrip(
                            elapsed: _elapsed,
                            locked: _mode == _RecMode.locked,
                            willCancel: _willCancel,
                            t: t,
                            onDiscard: _discard,
                          )
                        : _pill(c, t),
                  ),
                  const SizedBox(width: Space.sm),
                  if (_mode == _RecMode.locked)
                    _RoundAction(
                      icon: LucideIcons.check,
                      label: t('mobile.chat.sendVoice'),
                      filled: true,
                      onTap: _finish,
                    )
                  else if (showSend)
                    _SendButton(
                      loading: widget.sending,
                      label: t('mobile.chat.send'),
                      onTap: widget.enabled ? widget.onSend : null,
                    )
                  else
                    _MicButton(
                      recording: _mode == _RecMode.holding,
                      starting: _starting,
                      enabled: widget.enabled,
                      label: t('mobile.chat.recordVoice'),
                      onTap: _onMicTap,
                      onHoldStart: _beginHold,
                      onHoldMove: _updateHold,
                      onHoldEnd: _endHold,
                    ),
                ],
              ),
            ),
            if (_emojiOpen) _emojiPanel(c, t),
          ],
        ),
      ),
    );
  }

  Widget _pill(CareColors c, Translate t) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 128),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: c.border),
      ),
      padding: const EdgeInsets.fromLTRB(2, 2, 2, 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _PillAction(
            icon: _emojiOpen ? LucideIcons.keyboard : LucideIcons.smile,
            label: _emojiOpen ? t('mobile.chat.keyboard') : t('mobile.chat.emoji'),
            onTap: widget.enabled ? _toggleEmoji : null,
          ),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              enabled: widget.enabled,
              onChanged: widget.onChanged,
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
              style: TextStyle(
                  fontFamily: kFontFamily, fontSize: 16, color: c.text),
              // The app theme decorates inputs with a border; a chat pill draws
              // its own, so every border slot is cleared (and `filled` turned
              // off) to stop a second outline showing through.
              decoration: InputDecoration(
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: Space.sm),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                filled: false,
                hintText: t('p4Chat.thread.messageHint'),
                hintStyle: TextStyle(color: c.textMuted),
              ),
            ),
          ),
          _PillAction(
            icon: LucideIcons.paperclip,
            label: t('mobile.chat.attach'),
            onTap: widget.enabled ? widget.onAttach : null,
          ),
        ],
      ),
    );
  }

  Widget _emojiPanel(CareColors c, Translate t) {
    return SizedBox(
      height: 280,
      child: EmojiPicker(
        textEditingController: widget.controller,
        onEmojiSelected: (_, _) => widget.onChanged(widget.controller.text),
        onBackspacePressed: () => widget.onChanged(widget.controller.text),
        config: Config(
          height: 280,
          emojiViewConfig: EmojiViewConfig(
            columns: 8,
            emojiSizeMax: 28,
            backgroundColor: c.surface,
            gridPadding: const EdgeInsets.symmetric(
                horizontal: Space.sm, vertical: Space.xs),
            verticalSpacing: 2,
            horizontalSpacing: 2,
            noRecents: AppText(t('mobile.chat.emoji'),
                variant: TypeVariant.small, color: c.textMuted),
            loadingIndicator: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.2, color: c.brand(700)),
              ),
            ),
          ),
          categoryViewConfig: CategoryViewConfig(
            tabBarHeight: kMediaControl,
            backgroundColor: c.surface,
            indicatorColor: c.brand(700),
            iconColor: c.textMuted,
            iconColorSelected: c.brand(700),
            backspaceColor: c.brand(700),
            dividerColor: c.border,
            recentTabBehavior: RecentTabBehavior.RECENT,
          ),
          bottomActionBarConfig: BottomActionBarConfig(
            backgroundColor: c.surfaceMuted,
            buttonColor: c.brand(50),
            buttonIconColor: c.brand(700),
          ),
          searchViewConfig: SearchViewConfig(
            backgroundColor: c.surface,
            buttonIconColor: c.brand(700),
            hintText: t('mobile.common.search'),
            inputTextStyle:
                TextStyle(fontFamily: kFontFamily, color: c.text),
            hintTextStyle:
                TextStyle(fontFamily: kFontFamily, color: c.textMuted),
          ),
          skinToneConfig: SkinToneConfig(
            dialogBackgroundColor: c.surface,
            indicatorColor: c.borderStrong,
          ),
        ),
      ),
    );
  }
}

/// What the pill turns into while a voice note is being recorded: a pulsing
/// dot, the elapsed time, and the way out (slide, or the discard button when
/// recording hands-free).
class _RecordingStrip extends StatelessWidget {
  const _RecordingStrip({
    required this.elapsed,
    required this.locked,
    required this.willCancel,
    required this.t,
    required this.onDiscard,
  });

  final Duration elapsed;
  final bool locked;
  final bool willCancel;
  final Translate t;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final danger = c.feedback('danger600');
    final on = (elapsed.inMilliseconds ~/ 500).isEven;

    return Container(
      height: kMediaControl,
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      decoration: BoxDecoration(
        color: willCancel ? c.dangerSoft : c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: willCancel ? danger : c.border),
      ),
      child: Row(
        children: [
          AnimatedOpacity(
            opacity: on ? 1 : 0.25,
            duration: const Duration(milliseconds: 240),
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: danger, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: Space.sm),
          AppText(formatDuration(elapsed),
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
              color: c.text,
              numeric: true),
          const SizedBox(width: Space.md),
          Expanded(
            child: locked
                ? AppText(t('mobile.chat.recording'),
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    maxLines: 1)
                : Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(LucideIcons.chevronLeft,
                          size: 14,
                          color: willCancel ? danger : c.textMuted),
                      const SizedBox(width: 2),
                      Flexible(
                        child: AppText(
                          t('mobile.chat.discardRecording'),
                          variant: TypeVariant.caption,
                          weight: willCancel
                              ? AppFontWeight.bold
                              : AppFontWeight.regular,
                          color: willCancel ? danger : c.textMuted,
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
          ),
          if (locked) ...[
            const SizedBox(width: Space.sm),
            Semantics(
              button: true,
              label: t('mobile.chat.discardRecording'),
              child: InkWell(
                onTap: onDiscard,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 36,
                  height: kMediaControl,
                  child: Icon(LucideIcons.trash2, size: 18, color: danger),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The reply quote above the composer.
class _ReplyChip extends StatelessWidget {
  const _ReplyChip(this.message, {required this.onCancel, required this.t});
  final ChatMessage message;
  final VoidCallback onCancel;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final preview = message.isDeleted
        ? t('p4Chat.bubble.deleted')
        : switch (message.type) {
            MessageType.image => t('p4Chat.media.photo'),
            MessageType.file => t('p4Chat.media.file'),
            MessageType.voice => t('p4Chat.media.voice'),
            MessageType.call => t('p4Chat.call.incoming'),
            MessageType.text => message.body ?? '',
          };
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
      padding:
          const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.xs, Space.sm),
      decoration: BoxDecoration(
        color: c.brand(50),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        children: [
          Container(width: 3, height: 32, color: c.brand(700)),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4Chat.thread.replyingTo'),
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.bold,
                    color: c.brand(800)),
                AppText(preview,
                    variant: TypeVariant.small,
                    color: c.textMuted,
                    maxLines: 2),
              ],
            ),
          ),
          IconButton(
            tooltip: t('mobile.chat.cancelReply'),
            icon: Icon(LucideIcons.x, size: 18, color: c.textMuted),
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

/// An action that lives inside the composer pill.
class _PillAction extends StatelessWidget {
  const _PillAction({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Semantics(
      button: true,
      label: label,
      child: PressScale(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          color: Colors.transparent,
          child: Icon(icon,
              size: 20, color: onTap == null ? c.textSubtle : c.brand(700)),
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.onTap,
    required this.loading,
    required this.label,
  });
  final VoidCallback? onTap;
  final bool loading;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final on = onTap != null;
    return Semantics(
      button: true,
      label: label,
      child: PressScale(
        onTap: onTap,
        child: Container(
          width: kMediaControl,
          height: kMediaControl,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? c.brand(700) : c.surfaceMuted,
            shape: BoxShape.circle,
            border: on ? null : Border.all(color: c.border),
          ),
          child: loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.2, color: Colors.white),
                )
              : Icon(LucideIcons.arrowUp,
                  size: 20,
                  color: on
                      ? (c.isDark ? c.brand(950) : Colors.white)
                      : c.textMuted),
        ),
      ),
    );
  }
}

/// A plain round filled action (used for "send the voice note").
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Semantics(
      button: true,
      label: label,
      child: PressScale(
        onTap: onTap,
        child: Container(
          width: kMediaControl,
          height: kMediaControl,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? c.brand(700) : c.surfaceMuted,
            shape: BoxShape.circle,
            border: filled ? null : Border.all(color: c.border),
          ),
          child: Icon(icon,
              size: 20,
              color: filled
                  ? (c.isDark ? c.brand(950) : Colors.white)
                  : c.primaryText),
        ),
      ),
    );
  }
}

/// The mic: hold to record and release to send, or tap for a hands-free take.
class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.recording,
    required this.starting,
    required this.enabled,
    required this.label,
    required this.onTap,
    required this.onHoldStart,
    required this.onHoldMove,
    required this.onHoldEnd,
  });

  final bool recording;
  final bool starting;
  final bool enabled;
  final String label;
  final VoidCallback onTap;
  final VoidCallback onHoldStart;
  final ValueChanged<LongPressMoveUpdateDetails> onHoldMove;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        onLongPressStart: enabled ? (_) => onHoldStart() : null,
        onLongPressMoveUpdate: enabled ? onHoldMove : null,
        onLongPressEnd: enabled ? (_) => onHoldEnd() : null,
        child: AnimatedScale(
          scale: recording ? 1.12 : 1,
          duration: const Duration(milliseconds: 140),
          child: Container(
            width: kMediaControl,
            height: kMediaControl,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: !enabled
                  ? c.surfaceMuted
                  : (recording ? c.brand(700) : c.brand(50)),
              shape: BoxShape.circle,
              border: enabled ? null : Border.all(color: c.border),
            ),
            child: starting
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.2, color: c.brand(700)),
                  )
                : Icon(
                    LucideIcons.mic,
                    size: 20,
                    color: !enabled
                        ? c.textMuted
                        : (recording ? Colors.white : c.brand(700)),
                  ),
          ),
        ),
      ),
    );
  }
}
