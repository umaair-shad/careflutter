import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/motion/press_scale.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/chat_api.dart';
import '../data/chat_providers.dart';
import '../domain/chat_models.dart';
import 'chat_format.dart';

const _reactionEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Messages from the same sender land in one visual run while they stay inside
/// this window (and the same calendar day).
const _groupWindow = Duration(minutes: 5);

/// Bubbles never cross this share of the screen width.
const _bubbleMaxWidthFactor = 0.78;

/// A booking-scoped chat thread with a counterpart person. New messages route to
/// the conversation's `activeBookingId`; when that is null the thread is
/// read-only. Text + media (photo/file), replies, reactions, read ticks and
/// live typing are all wired to the realtime gateway.
class ChatThreadScreen extends ConsumerStatefulWidget {
  const ChatThreadScreen({
    super.key,
    required this.counterpartUserId,
    this.counterpartName,
  });

  final String counterpartUserId;
  final String? counterpartName;

  @override
  ConsumerState<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends ConsumerState<ChatThreadScreen> {
  final _composer = TextEditingController();
  final _focus = FocusNode();
  StreamSubscription<RealtimeEvent>? _rtSub;
  Timer? _typingStopTimer;
  Timer? _otherTypingClearTimer;
  bool _otherTyping = false;
  bool _wasTyping = false;
  bool _busy = false;
  ChatMessage? _replyTo;

  String get _counterpartId => widget.counterpartUserId;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) _markRead();
    });
    _rtSub = ref.read(realtimeServiceProvider).events.listen(_onRealtime);
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
  }

  @override
  void dispose() {
    _sendTyping(false);
    _typingStopTimer?.cancel();
    _otherTypingClearTimer?.cancel();
    _rtSub?.cancel();
    _composer.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ---- Realtime -------------------------------------------------------------

  Conversation? get _convo =>
      ref.read(conversationProvider(_counterpartId));

  void _onRealtime(RealtimeEvent e) {
    if (!mounted) return;
    final data = e.data;
    final map = data is Map ? data : const {};

    if (e.event == 'entity.updated' && map['type'] == 'chat_message') {
      // A message was created / deleted / read somewhere in this pair.
      _refreshMessages();
      if (map['action'] == 'created') _markRead();
      return;
    }
    if (e.event == 'message.reaction') {
      _refreshMessages();
      return;
    }
    if (e.event == 'chat:typing') {
      final userId = map['userId'];
      final bookingIds = _convo?.bookingIds ?? const [];
      final relevant = userId == _counterpartId &&
          (bookingIds.isEmpty || bookingIds.contains(map['bookingId']));
      if (!relevant) return;
      final isTyping = map['isTyping'] == true;
      setState(() => _otherTyping = isTyping);
      _otherTypingClearTimer?.cancel();
      if (isTyping) {
        _otherTypingClearTimer = Timer(
          const Duration(seconds: 4),
          () => mounted ? setState(() => _otherTyping = false) : null,
        );
      }
    }
  }

  void _refreshMessages() {
    ref.invalidate(conversationMessagesProvider(_counterpartId));
    ref.invalidate(conversationsProvider);
  }

  // ---- Actions --------------------------------------------------------------

  Future<void> _markRead() async {
    try {
      await ref.read(chatApiProvider).markConversationRead(_counterpartId);
      ref.invalidate(conversationsProvider);
    } catch (_) {/* best-effort read receipt */}
  }

  void _onComposerChanged(String _) {
    _sendTyping(true);
    _typingStopTimer?.cancel();
    _typingStopTimer =
        Timer(const Duration(seconds: 2), () => _sendTyping(false));
  }

  void _sendTyping(bool isTyping) {
    final bookingId = _convo?.activeBookingId;
    if (bookingId == null) return;
    if (isTyping == _wasTyping) return;
    _wasTyping = isTyping;
    ref
        .read(realtimeServiceProvider)
        .emit('chat:typing', {'bookingId': bookingId, 'isTyping': isTyping});
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    final bookingId = _convo?.activeBookingId;
    if (text.isEmpty || bookingId == null || _busy) return;
    setState(() => _busy = true);
    _sendTyping(false);
    try {
      await ref.read(chatApiProvider).sendMessage(
            bookingId,
            text,
            replyToId: _replyTo?.id,
          );
      _composer.clear();
      setState(() => _replyTo = null);
      _refreshMessages();
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _react(ChatMessage m, String emoji) async {
    try {
      await ref.read(chatApiProvider).reactToMessage(m.bookingId, m.id, emoji);
      _refreshMessages();
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    }
  }

  Future<void> _delete(ChatMessage m) async {
    try {
      await ref.read(chatApiProvider).deleteMessage(m.bookingId, m.id);
      _refreshMessages();
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    }
  }

  // ---- Media attachments ----------------------------------------------------

  void _openAttachSheet() {
    final c = context.care;
    final t = ref.read(translateProvider);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: Space.md),
            const _SheetHandle(),
            const SizedBox(height: Space.sm),
            _SheetTile(
              icon: LucideIcons.image,
              label: t('p4Chat.attach.photo'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _pickPhoto();
              },
            ),
            _SheetTile(
              icon: LucideIcons.paperclip,
              label: t('p4Chat.attach.file'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _pickFile();
              },
            ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPhoto() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      await _upload(PickedMedia(
        bytes: bytes,
        filename: x.name,
        mimeType: x.mimeType ?? _guessMime(x.name),
      ));
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    }
  }

  Future<void> _pickFile() async {
    try {
      final f = await FilePicker.pickFile();
      if (f == null) return;
      final bytes = await f.readAsBytes();
      await _upload(PickedMedia(
        bytes: bytes,
        filename: f.name,
        mimeType: _guessMime(f.name),
      ));
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    }
  }

  Future<void> _upload(PickedMedia media) async {
    final bookingId = _convo?.activeBookingId;
    if (bookingId == null || _busy) return;
    final caption = _composer.text.trim();
    setState(() => _busy = true);
    try {
      await ref.read(chatApiProvider).uploadMedia(
            bookingId,
            media,
            caption: caption.isEmpty ? null : caption,
            replyToId: _replyTo?.id,
          );
      _composer.clear();
      setState(() => _replyTo = null);
      _refreshMessages();
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---- Long-press menu ------------------------------------------------------

  void _openMessageMenu(ChatMessage m, bool isMine) {
    if (m.isDeleted) return;
    final c = context.care;
    final t = ref.read(translateProvider);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: Space.md),
            const _SheetHandle(),
            const SizedBox(height: Space.sm),
            // Emoji toggle row.
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final emoji in _reactionEmojis)
                  PressScale(
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _react(m, emoji);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(Space.sm),
                      child: Text(emoji, style: const TextStyle(fontSize: 28)),
                    ),
                  ),
              ],
            ),
            if (isMine) ...[
              Divider(color: c.border, height: Space.lg),
              _SheetTile(
                icon: LucideIcons.reply,
                label: t('p4Chat.menu.reply'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  setState(() => _replyTo = m);
                  _focus.requestFocus();
                },
              ),
              _SheetTile(
                icon: LucideIcons.trash2,
                label: t('p4Chat.menu.delete'),
                danger: true,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _delete(m);
                },
              ),
            ] else
              _SheetTile(
                icon: LucideIcons.reply,
                label: t('p4Chat.menu.reply'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  setState(() => _replyTo = m);
                  _focus.requestFocus();
                },
              ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
  }

  // ---- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final convosAsync = ref.watch(conversationsProvider);
    final convo = ref.watch(conversationProvider(_counterpartId));
    final me = ref.watch(currentUserIdProvider);
    final messagesAsync = ref.watch(conversationMessagesProvider(_counterpartId));
    final name = convo?.counterpartName.isNotEmpty == true
        ? convo!.counterpartName
        : (widget.counterpartName ?? t('p4Chat.thread.defaultName'));

    final canSend = convo?.activeBookingId != null;
    final convoLoading = convosAsync.isLoading && convo == null;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
              child: Avatar(name: name, size: 36),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(name,
                      variant: TypeVariant.body,
                      weight: AppFontWeight.bold,
                      maxLines: 1),
                  if (_otherTyping)
                    AppText(t('p4Chat.thread.typing'),
                        variant: TypeVariant.caption, color: c.primaryText),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: t('p4Chat.thread.call'),
            icon: Icon(LucideIcons.phone, color: c.primaryText),
            onPressed: () {
              // A call is scoped to a visit, but a chat conversation only
              // carries bookingIds (no visitId), so there's nothing cheap to
              // resolve here — point the user at the visit screen instead.
              AppToast.show(context, t('p4Chat.thread.callFromVisit'));
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: messagesAsync.when(
              loading: () => const _MessagesLoading(),
              error: (e, _) => ListView(
                children: [
                  const SizedBox(height: Space.xxxl),
                  ErrorView(
                    error: e,
                    onRetry: () => ref.invalidate(
                        conversationMessagesProvider(_counterpartId)),
                  ),
                ],
              ),
              data: (page) {
                final items = page.items;
                if (items.isEmpty) {
                  return ListView(
                    children: [
                      const SizedBox(height: Space.xxxl),
                      _ThreadEmpty(t: t),
                    ],
                  );
                }
                // items are newest-first; the list is reversed so index 0 sits
                // at the bottom. items[i + 1] is therefore the message *above*
                // (older) and items[i - 1] the one *below* (newer).
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: Space.md),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final m = items[i];
                    final isMine = me != null && m.senderId == me;
                    final older = i + 1 < items.length ? items[i + 1] : null;
                    final newer = i > 0 ? items[i - 1] : null;

                    // A day chip goes above the first message of each calendar
                    // day (and above the oldest message we have).
                    final newDay =
                        older == null || !_sameDay(m.createdAt, older.createdAt);
                    final showDay = newDay && m.createdAt != null;
                    // Runs: same sender, same day, within _groupWindow.
                    final runStart = older == null || !_sameRun(m, older);
                    final runEnd = newer == null || !_sameRun(m, newer);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDay)
                          _DaySeparator(label: _dayLabel(m.createdAt!, t))
                        else
                          SizedBox(height: runStart ? Space.sm : 2),
                        _MessageRow(
                          message: m,
                          isMine: isMine,
                          counterpartName: name,
                          currentUserId: me,
                          runEnd: runEnd,
                          t: t,
                          onLongPress: () => _openMessageMenu(m, isMine),
                          onReact: (emoji) => _react(m, emoji),
                          onImageTap:
                              m.url == null ? null : () => _openImage(m.url!),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          if (_otherTyping) _TypingBar(name: name, t: t),
          _Composer(
            t: t,
            controller: _composer,
            focusNode: _focus,
            enabled: canSend && !_busy,
            loading: _busy,
            readOnly: !canSend && !convoLoading,
            replyTo: _replyTo,
            onChanged: _onComposerChanged,
            onAttach: _openAttachSheet,
            onSend: _send,
            onCancelReply: () => setState(() => _replyTo = null),
          ),
        ],
      ),
    );
  }

  void _openImage(String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.9),
      builder: (dialogCtx) => GestureDetector(
        onTap: () => Navigator.pop(dialogCtx),
        child: InteractiveViewer(
          child: Center(
            child: Image.network(url, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }

  String _msg(Object e) {
    final s = e.toString();
    return s.startsWith('ApiError') ? s.replaceFirst(RegExp(r'^ApiError\(\d+, '), '').replaceFirst(RegExp(r'\)$'), '') : ref.read(translateProvider)('p4Chat.thread.error');
  }
}

// ---- Grouping helpers -------------------------------------------------------

bool _sameDay(DateTime? a, DateTime? b) =>
    a != null &&
    b != null &&
    a.year == b.year &&
    a.month == b.month &&
    a.day == b.day;

/// Two messages belong to the same visual run when the same person sent them on
/// the same day inside [_groupWindow]. A message without a timestamp never
/// groups (the model allows a null `createdAt`).
bool _sameRun(ChatMessage a, ChatMessage b) {
  if (a.senderId != b.senderId) return false;
  final ta = a.createdAt;
  final tb = b.createdAt;
  if (ta == null || tb == null) return false;
  if (!_sameDay(ta, tb)) return false;
  return ta.difference(tb).abs() <= _groupWindow;
}

const _monthKeys = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun',
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

/// Day-separator label: "Today"/"Yesterday" for the two most recent days
/// (shared `labels.time` keys), otherwise the chat namespace's month/day form.
String _dayLabel(DateTime at, Translate t) {
  final now = DateTime.now();
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return t('labels.time.today');
  if (diff == 1) return t('labels.time.yesterday');
  final month = t('p4Chat.time.months.${_monthKeys[at.month - 1]}');
  return t('p4Chat.time.monthDay', {'month': month, 'day': at.day});
}

// ---- Private widgets --------------------------------------------------------

/// A centred mint pill marking the start of a calendar day.
class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Center(
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: Space.md, vertical: 5),
          decoration: BoxDecoration(
            color: c.brand(50),
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: AppText(label,
              variant: TypeVariant.caption,
              weight: AppFontWeight.semibold,
              color: c.textMuted,
              maxLines: 1),
        ),
      ),
    );
  }
}

/// One row of the thread: the counterpart's avatar (on the last bubble of an
/// incoming run only) plus the bubble and its reaction chips.
class _MessageRow extends StatelessWidget {
  const _MessageRow({
    required this.message,
    required this.isMine,
    required this.counterpartName,
    required this.currentUserId,
    required this.runEnd,
    required this.t,
    required this.onLongPress,
    required this.onReact,
    this.onImageTap,
  });

  final ChatMessage message;
  final bool isMine;
  final String counterpartName;
  final String? currentUserId;

  /// True on the newest bubble of a run — the one that carries the avatar,
  /// the timestamp and the ticks.
  final bool runEnd;
  final Translate t;
  final VoidCallback onLongPress;
  final ValueChanged<String> onReact;
  final VoidCallback? onImageTap;

  static const double _avatarSize = 28;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment:
          isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onLongPress: onLongPress,
          child: _Bubble(
            message: message,
            isMine: isMine,
            showMeta: runEnd || message.editedAt != null,
            t: t,
            onImageTap: onImageTap,
          ),
        ),
        if (message.reactions.isNotEmpty)
          _Reactions(
            reactions: message.reactions,
            currentUserId: currentUserId,
            onReact: onReact,
          ),
      ],
    );

    if (isMine) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [Expanded(child: column)],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(
          width: _avatarSize,
          child: runEnd
              ? Avatar(name: counterpartName, size: _avatarSize)
              : null,
        ),
        const SizedBox(width: Space.sm),
        Expanded(child: column),
      ],
    );
  }
}

/// The bubble itself: teal + white for mine, surface + hairline for theirs,
/// with the corner nearest the sender squared off.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.isMine,
    required this.showMeta,
    required this.t,
    this.onImageTap,
  });

  final ChatMessage message;
  final bool isMine;
  final bool showMeta;
  final Translate t;
  final VoidCallback? onImageTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final bg = isMine ? c.brand(700) : c.surface;
    final fg = isMine ? Colors.white : c.text;
    final subFg =
        isMine ? Colors.white.withValues(alpha: 0.7) : c.textMuted;
    final isPhoto = message.type == MessageType.image && !message.isDeleted;

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * _bubbleMaxWidthFactor,
      ),
      padding: isPhoto
          ? const EdgeInsets.all(Space.xs)
          : const EdgeInsets.symmetric(
              horizontal: Space.md, vertical: Space.sm),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isMine ? 18 : 6),
          bottomRight: Radius.circular(isMine ? 6 : 18),
        ),
        border: isMine ? null : Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.replyTo != null)
            _ReplyPreviewBlock(message.replyTo!, isMine: isMine, t: t),
          _content(context, fg, subFg),
          if (showMeta) ...[
            const SizedBox(height: 2),
            _meta(subFg),
          ],
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Color fg, Color subFg) {
    if (message.isDeleted) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.ban, size: 14, color: subFg),
          const SizedBox(width: Space.xs),
          AppText(t('p4Chat.bubble.deleted'),
              variant: TypeVariant.small, color: subFg),
        ],
      );
    }

    switch (message.type) {
      case MessageType.text:
        return AppText(message.body ?? '',
            variant: TypeVariant.body, color: fg);

      case MessageType.image:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            PressScale(
              onTap: onImageTap,
              scale: 0.99,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.md + 2),
                child: message.url == null
                    ? _mediaFallback(context, LucideIcons.image)
                    : Image.network(
                        message.url!,
                        fit: BoxFit.cover,
                        loadingBuilder: (ctx, child, progress) =>
                            progress == null
                                ? child
                                : _mediaFallback(ctx, LucideIcons.image),
                        errorBuilder: (ctx, _, _) =>
                            _mediaFallback(ctx, LucideIcons.imageOff),
                      ),
              ),
            ),
            if ((message.body ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(
                    top: Space.xs, left: Space.xs, right: Space.xs),
                child: AppText(message.body!,
                    variant: TypeVariant.body, color: fg),
              ),
          ],
        );

      case MessageType.file:
        return _FileRow(
          icon: LucideIcons.fileText,
          title: t('p4Chat.bubble.document'),
          subtitle: formatBytes(message.sizeBytes),
          fg: fg,
          subFg: subFg,
          caption: message.body,
        );

      case MessageType.voice:
        return _FileRow(
          icon: LucideIcons.mic,
          title: t('p4Chat.bubble.voice'),
          subtitle: formatBytes(message.sizeBytes),
          fg: fg,
          subFg: subFg,
          caption: message.body,
          leadingPlay: true,
        );
    }
  }

  Widget _mediaFallback(BuildContext context, IconData icon) {
    final c = context.care;
    return Container(
      width: 200,
      height: 150,
      alignment: Alignment.center,
      color: c.surfaceMuted,
      child: Icon(icon, color: c.textMuted, size: 32),
    );
  }

  /// Time bottom-right, plus the delivery/read tick on my own messages
  /// (`readAt` is the only delivery state the model carries).
  Widget _meta(Color subFg) {
    final time = message.createdAt == null ? '' : clockTime(message.createdAt!);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (message.editedAt != null && !message.isDeleted) ...[
          AppText(t('p4Chat.bubble.edited'),
              variant: TypeVariant.caption, color: subFg),
          const SizedBox(width: Space.xs),
        ],
        AppText(time, variant: TypeVariant.caption, color: subFg, numeric: true),
        if (isMine && !message.isDeleted) ...[
          const SizedBox(width: 3),
          Icon(
            message.isRead ? LucideIcons.checkCheck : LucideIcons.check,
            size: 14,
            color: subFg,
          ),
        ],
      ],
    );
  }
}

/// The quoted message shown at the top of a reply bubble.
class _ReplyPreviewBlock extends StatelessWidget {
  const _ReplyPreviewBlock(this.reply, {required this.isMine, required this.t});
  final ReplyPreview reply;
  final bool isMine;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final base = isMine ? Colors.white : c.text;
    final accent = isMine ? Colors.white.withValues(alpha: 0.6) : c.brand(700);
    final preview = reply.isDeleted
        ? t('p4Chat.bubble.deleted')
        : switch (reply.type) {
            MessageType.image => t('p4Chat.media.photo'),
            MessageType.file => t('p4Chat.media.file'),
            MessageType.voice => t('p4Chat.media.voice'),
            MessageType.text => reply.body ?? '',
          };
    return Container(
      margin: const EdgeInsets.only(bottom: Space.xs),
      padding: const EdgeInsets.fromLTRB(Space.sm, Space.xs, Space.sm, Space.xs),
      decoration: BoxDecoration(
        color: base.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: AppText(
        preview,
        variant: TypeVariant.small,
        color: base.withValues(alpha: 0.85),
        maxLines: 2,
      ),
    );
  }
}

/// A document / voice attachment line inside a bubble.
class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.fg,
    required this.subFg,
    this.caption,
    this.leadingPlay = false,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Color fg;
  final Color subFg;
  final String? caption;
  final bool leadingPlay;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(leadingPlay ? LucideIcons.play : icon, size: 22, color: fg),
            const SizedBox(width: Space.sm),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppText(title,
                      variant: TypeVariant.small,
                      weight: AppFontWeight.semibold,
                      color: fg,
                      maxLines: 1),
                  if (subtitle.isNotEmpty)
                    AppText(subtitle,
                        variant: TypeVariant.caption, color: subFg),
                ],
              ),
            ),
          ],
        ),
        if ((caption ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: AppText(caption!, variant: TypeVariant.body, color: fg),
          ),
      ],
    );
  }
}

/// Reaction chips under a bubble, grouped by emoji with counts.
class _Reactions extends StatelessWidget {
  const _Reactions({
    required this.reactions,
    required this.currentUserId,
    required this.onReact,
  });
  final List<MessageReaction> reactions;
  final String? currentUserId;
  final ValueChanged<String> onReact;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final counts = <String, int>{};
    final mine = <String>{};
    for (final r in reactions) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
      if (currentUserId != null && r.userId == currentUserId) mine.add(r.emoji);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: Space.xs,
        children: [
          for (final entry in counts.entries)
            PressScale(
              onTap: () => onReact(entry.key),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: mine.contains(entry.key) ? c.brand(50) : c.surface,
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(
                    color: mine.contains(entry.key) ? c.brand(700) : c.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(entry.key, style: const TextStyle(fontSize: 13)),
                    if (entry.value > 1) ...[
                      const SizedBox(width: 3),
                      AppText('${entry.value}',
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          numeric: true),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TypingBar extends StatelessWidget {
  const _TypingBar({required this.name, required this.t});
  final String name;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(
            left: Space.lg, bottom: Space.xs, top: Space.xs),
        child: AppText(t('p4Chat.thread.typingNamed', {'name': name}),
            variant: TypeVariant.caption, color: c.textMuted),
      ),
    );
  }
}

/// The pinned composer: one pill field carrying the attachment action, with a
/// round teal send button beside it.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.t,
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.loading,
    required this.readOnly,
    required this.replyTo,
    required this.onChanged,
    required this.onAttach,
    required this.onSend,
    required this.onCancelReply,
  });

  final Translate t;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool loading;
  final bool readOnly;
  final ChatMessage? replyTo;
  final ValueChanged<String> onChanged;
  final VoidCallback onAttach;
  final VoidCallback onSend;
  final VoidCallback onCancelReply;

  @override
  Widget build(BuildContext context) {
    final c = context.care;

    if (readOnly) {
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
            if (replyTo != null)
              _ReplyChip(replyTo!, onCancel: onCancelReply, t: t),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  Space.md, Space.sm, Space.md, Space.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 128),
                      decoration: BoxDecoration(
                        color: c.surfaceMuted,
                        borderRadius: BorderRadius.circular(Radii.pill),
                        border: Border.all(color: c.border),
                      ),
                      padding: const EdgeInsets.fromLTRB(4, 2, Space.md, 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _PillAction(
                            icon: LucideIcons.paperclip,
                            onTap: enabled ? onAttach : null,
                          ),
                          Expanded(
                            child: TextField(
                              controller: controller,
                              focusNode: focusNode,
                              enabled: enabled,
                              onChanged: onChanged,
                              minLines: 1,
                              maxLines: 5,
                              textInputAction: TextInputAction.newline,
                              style: TextStyle(
                                  fontFamily: kFontFamily,
                                  fontSize: 16,
                                  color: c.text),
                              // The app theme decorates inputs with a border;
                              // a chat pill draws its own, so every border slot
                              // is cleared (and `filled` turned off) to stop a
                              // second outline showing through.
                              decoration: InputDecoration(
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    vertical: Space.sm),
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
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  _SendButton(
                    loading: loading,
                    onTap: enabled ? onSend : null,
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
            MessageType.text => message.body ?? '',
          };
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
      padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.xs, Space.sm),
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
                    maxLines: 1),
              ],
            ),
          ),
          IconButton(
            icon: Icon(LucideIcons.x, size: 18, color: c.textMuted),
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}

/// The attachment action that lives inside the composer pill.
class _PillAction extends StatelessWidget {
  const _PillAction({required this.icon, this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        color: Colors.transparent,
        child: Icon(icon,
            size: 20, color: onTap == null ? c.textSubtle : c.brand(700)),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.onTap, required this.loading});
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final on = onTap != null;
    return PressScale(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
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
                size: 20, color: on ? Colors.white : c.textMuted),
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: c.borderStrong,
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
      ),
    );
  }
}

class _SheetTile extends StatelessWidget {
  const _SheetTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final color = danger ? c.feedback('danger600') : c.text;
    final tint = danger ? c.dangerSoft : c.brand(50);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Space.xl, vertical: Space.sm + 2),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: Space.md),
            AppText(label,
                variant: TypeVariant.body,
                weight: AppFontWeight.semibold,
                color: color),
          ],
        ),
      ),
    );
  }
}

/// Empty thread: a mint disc, a bold line and a muted line.
class _ThreadEmpty extends StatelessWidget {
  const _ThreadEmpty({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: Space.xl, vertical: Space.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration:
                BoxDecoration(color: c.brand(50), shape: BoxShape.circle),
            child: Icon(LucideIcons.messageSquare,
                size: 30, color: c.brand(700)),
          ),
          const SizedBox(height: Space.md),
          AppText(t('p4Chat.thread.empty.title'),
              variant: TypeVariant.lead,
              weight: AppFontWeight.extrabold,
              align: TextAlign.center),
          const SizedBox(height: 4),
          AppText(t('p4Chat.thread.empty.text'),
              variant: TypeVariant.small,
              color: c.textMuted,
              align: TextAlign.center),
        ],
      ),
    );
  }
}

class _MessagesLoading extends StatelessWidget {
  const _MessagesLoading();

  @override
  Widget build(BuildContext context) {
    return ListView(
      reverse: true,
      padding: const EdgeInsets.all(Space.lg),
      children: [
        for (var i = 0; i < 6; i++)
          Align(
            alignment: i.isEven ? Alignment.centerLeft : Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xs + 2),
              child: Skeleton(
                  height: 42, width: 190 - (i * 12).toDouble(), radius: 18),
            ),
          ),
      ],
    );
  }
}

/// Best-effort MIME inference from a filename extension.
String _guessMime(String filename) {
  final dot = filename.lastIndexOf('.');
  final ext = dot == -1 ? '' : filename.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'pdf' => 'application/pdf',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    'm4a' => 'audio/mp4',
    'mp3' => 'audio/mpeg',
    'aac' => 'audio/aac',
    'wav' => 'audio/wav',
    'ogg' || 'oga' => 'audio/ogg',
    _ => 'application/octet-stream',
  };
}
