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
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/chat_api.dart';
import '../data/chat_providers.dart';
import '../domain/chat_models.dart';
import 'conversations_list.dart' show Avatar;
import 'message_bubble.dart';

const _reactionEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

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
            Avatar(name: name, size: 34),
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
                      EmptyView(
                        icon: LucideIcons.messageSquare,
                        title: t('p4Chat.thread.empty.title'),
                        text: t('p4Chat.thread.empty.text'),
                      ),
                    ],
                  );
                }
                // items are newest-first; reverse the list view so newest sits
                // at the bottom.
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: Space.md),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final m = items[i];
                    final isMine = me != null && m.senderId == me;
                    return MessageBubble(
                      message: m,
                      isMine: isMine,
                      currentUserId: me,
                      t: t,
                      onLongPress: () => _openMessageMenu(m, isMine),
                      onReact: (emoji) => _react(m, emoji),
                      onImageTap: m.url == null
                          ? null
                          : () => _openImage(m.url!),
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

// ---- Private widgets --------------------------------------------------------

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
                  Space.sm, Space.sm, Space.sm, Space.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _CircleIconButton(
                    icon: LucideIcons.plus,
                    onTap: enabled ? onAttach : null,
                  ),
                  const SizedBox(width: Space.xs),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 120),
                      decoration: BoxDecoration(
                        color: c.surfaceMuted,
                        borderRadius: BorderRadius.circular(Radii.xl),
                        border: Border.all(color: c.border),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg, vertical: Space.sm),
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        enabled: enabled,
                        onChanged: onChanged,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,
                        style: TextStyle(
                            fontFamily: kFontFamily, fontSize: 16, color: c.text),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false,
                          hintText: t('p4Chat.thread.messageHint'),
                          hintStyle: TextStyle(color: c.textMuted),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.xs),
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
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, 0),
      child: Row(
        children: [
          Container(width: 3, height: 32, color: c.primary),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(t('p4Chat.thread.replyingTo'),
                    variant: TypeVariant.caption,
                    weight: AppFontWeight.semibold,
                    color: c.primaryText),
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

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return PressScale(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          shape: BoxShape.circle,
          border: Border.all(color: c.border),
        ),
        child: Icon(icon, size: 20, color: onTap == null ? c.textMuted : c.text),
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
    return PressScale(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: onTap == null ? c.surfaceMuted : c.primary,
          shape: BoxShape.circle,
        ),
        child: loading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2.2, color: c.onPrimary),
              )
            : Icon(LucideIcons.arrowUp,
                size: 20, color: onTap == null ? c.textMuted : c.onPrimary),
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
    final color = danger ? c.danger : c.text;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: Space.xl, vertical: Space.md),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: Space.lg),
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
              padding: const EdgeInsets.symmetric(vertical: Space.sm),
              child: Skeleton(
                  height: 40, width: 180 - (i * 10).toDouble(), radius: 16),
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
