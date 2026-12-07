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
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../../auth/state/auth_controller.dart';
import '../../calling/call_controller.dart';
import '../../calling/data/call_visit_resolver.dart';
import '../data/chat_api.dart';
import '../data/chat_providers.dart';
import '../data/chat_uploads.dart';
import '../data/voice_player.dart';
import '../domain/chat_models.dart';
import '../domain/upload_task.dart';
import 'chat_composer.dart';
import 'chat_format.dart';
import 'chat_media.dart';
import 'photo_viewer.dart';
import 'upload_bubble.dart';
import 'video_view.dart';
import 'voice_note.dart';

const _reactionEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Messages from the same sender land in one visual run while they stay inside
/// this window (and the same calendar day).
const _groupWindow = Duration(minutes: 5);

/// Server-side cap for chat media; checked here so a huge file is refused
/// before it is read into memory.
const int _maxMediaBytes = 200 * 1024 * 1024;

/// A booking-scoped chat thread with a counterpart person. New messages route to
/// the conversation's `activeBookingId`; when that is null the thread is
/// read-only. Text, media (photo/video/file/voice), replies, reactions, read
/// ticks and live typing are all wired to the realtime gateway.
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
  bool _callResolving = false;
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
    // Leaving the thread stops whatever voice note was playing; the uploads
    // queue is app-scoped on purpose and keeps running.
    try {
      ref.read(voicePlayerProvider.notifier).stop();
    } catch (_) {/* provider already gone */}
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
      // Refresh the thread too: our own messages' read receipts (double ticks)
      // come back from the server, not from the local mark-read call.
      ref.invalidate(conversationMessagesProvider(_counterpartId));
      ref.invalidate(conversationsProvider);
    } catch (_) {/* best-effort read receipt */}
  }

  /// Places the same real WebRTC call the visit screens place. Chat is
  /// booking-scoped, so the booking id is resolved to a live, still-open visit
  /// id first; the gateway will not accept a booking id in `call:invite`.
  Future<void> _startCall() async {
    if (_callResolving) return;
    final t = ref.read(translateProvider);
    final controller = ref.read(callControllerProvider.notifier);
    if (ref.read(callControllerProvider).phase != CallPhase.idle) {
      AppToast.show(context, t('p4Chat.thread.callAlreadyActive'), error: true);
      return;
    }

    final convo = _convo;
    final bookingId = convo?.activeBookingId ??
        (convo == null || convo.bookingIds.isEmpty
            ? null
            : convo.bookingIds.first);
    if (bookingId == null) {
      AppToast.show(context, t('p4Chat.thread.callNoBooking'), error: true);
      return;
    }

    setState(() => _callResolving = true);
    try {
      final visitId = await ref
          .read(callVisitResolverProvider)
          .openVisitIdForBooking(bookingId);
      if (!mounted) return;
      if (visitId == null) {
        AppToast.show(context, t('p4Chat.thread.callUnavailable'), error: true);
        return;
      }
      final counterpart = convo?.counterpartName;
      await controller.startCall(
        visitId,
        peerName: (counterpart == null || counterpart.trim().isEmpty)
            ? widget.counterpartName
            : counterpart,
        peerPhotoUrl: convo?.counterpartPhotoUrl,
      );
    } finally {
      if (mounted) setState(() => _callResolving = false);
    }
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
    final t = ref.read(translateProvider);
    showAppSheet<void>(
      context: context,
      title: t('mobile.chat.attach'),
      subtitle: t('mobile.chat.attachHint'),
      body: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SheetTile(
            icon: LucideIcons.image,
            label: t('mobile.chat.photoFromGallery'),
            inset: Space.xs,
            onTap: () {
              Navigator.pop(sheetCtx);
              _pickPhoto();
            },
          ),
          _SheetTile(
            icon: LucideIcons.video,
            label: t('mobile.chat.videoFromGallery'),
            inset: Space.xs,
            onTap: () {
              Navigator.pop(sheetCtx);
              _pickVideo();
            },
          ),
          _SheetTile(
            icon: LucideIcons.paperclip,
            label: t('mobile.chat.document'),
            inset: Space.xs,
            onTap: () {
              Navigator.pop(sheetCtx);
              _pickFile();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickPhoto() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (x == null) return;
      await _enqueueXFile(x);
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    }
  }

  Future<void> _pickVideo() async {
    try {
      final x = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (x == null) return;
      await _enqueueXFile(x);
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    }
  }

  Future<void> _enqueueXFile(XFile x) async {
    if (!await _withinLimit(await x.length())) return;
    final bytes = await x.readAsBytes();
    _enqueue(PickedMedia(
      bytes: bytes,
      filename: x.name,
      mimeType: x.mimeType ?? guessMime(x.name),
    ));
  }

  Future<void> _pickFile() async {
    try {
      final f = await FilePicker.pickFile();
      if (f == null) return;
      final len = await f.length() ?? 0;
      if (!await _withinLimit(len)) return;
      final bytes = await f.readAsBytes();
      _enqueue(PickedMedia(
        bytes: bytes,
        filename: f.name,
        mimeType: guessMime(f.name),
      ));
    } catch (e) {
      if (mounted) AppToast.show(context, _msg(e), error: true);
    }
  }

  Future<bool> _withinLimit(int bytes) async {
    if (bytes <= _maxMediaBytes) return true;
    if (mounted) {
      AppToast.show(
          context, ref.read(translateProvider)('mobile.common.chatFileTooBig'),
          error: true);
    }
    return false;
  }

  /// Hands a picked file to the upload queue. The caption and reply are taken
  /// from the composer the moment it is queued, then cleared, so the user can
  /// carry on typing while bytes go out.
  void _enqueue(PickedMedia media) {
    final bookingId = _convo?.activeBookingId;
    if (bookingId == null) return;
    final caption = _composer.text.trim();
    ref.read(chatUploadsProvider.notifier).enqueue(
          bookingId: bookingId,
          counterpartUserId: _counterpartId,
          media: media,
          caption: caption.isEmpty ? null : caption,
          replyToId: _replyTo?.id,
        );
    _composer.clear();
    _sendTyping(false);
    if (mounted) setState(() => _replyTo = null);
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
    final myProfile = ref.watch(authControllerProvider.select((s) => s.me));
    final messagesAsync = ref.watch(conversationMessagesProvider(_counterpartId));
    final name = convo?.counterpartName.isNotEmpty == true
        ? convo!.counterpartName
        : (widget.counterpartName ?? t('p4Chat.thread.defaultName'));
    final peerPhotoUrl = convo?.counterpartPhotoUrl;

    final canSend = convo?.activeBookingId != null;
    final convoLoading = convosAsync.isLoading && convo == null;

    // Outgoing uploads for this thread, oldest first. Confirmed uploads are
    // rendered as regular message bubbles (see `bridging`) so the image stays
    // put until the server list catches up; only still-active uploads get a
    // progress bubble.
    final allUploads = [
      for (final u in ref.watch(chatUploadsProvider))
        if (u.counterpartUserId == _counterpartId) u,
    ];
    final uploads = [
      for (final u in allUploads)
        if (u.status != UploadStatus.confirming || u.confirmedMessage == null)
          u,
    ];
    // Newest-first, matching the message page's ordering.
    final bridging = [
      for (final u in allUploads.reversed)
        if (u.status == UploadStatus.confirming && u.confirmedMessage != null)
          u.confirmedMessage!,
    ];
    final bridgingIds = bridging.map((m) => m.id).toSet();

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
              child: Avatar(name: name, photoUrl: peerPhotoUrl, size: 36),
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
                      maxLines: 2),
                  if (_otherTyping)
                    AppText(t('p4Chat.thread.typing'),
                        variant: TypeVariant.caption, color: c.primaryText),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (canSend)
            IconButton(
              tooltip: t('p4Chat.thread.call'),
              icon: Icon(LucideIcons.phone, color: c.primaryText),
              onPressed: _startCall,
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
                // Merge server-confirmed messages that the refreshed page does
                // not contain yet, and hide any duplicates once it does.
                final items = [
                  ...bridging,
                  ...page.items.where((m) => !bridgingIds.contains(m.id)),
                ];
                if (items.isEmpty && uploads.isEmpty) {
                  return ListView(
                    children: [
                      const SizedBox(height: Space.xxxl),
                      _ThreadEmpty(t: t),
                    ],
                  );
                }

                // Every photo in the loaded page, oldest first — the gallery the
                // viewer swipes through — plus where each message sits in it.
                final photos = <ChatPhoto>[];
                final photoIndex = <String, int>{};
                for (var k = items.length - 1; k >= 0; k--) {
                  final m = items[k];
                  if (m.type != MessageType.image ||
                      m.isDeleted ||
                      m.url == null) {
                    continue;
                  }
                  photoIndex[m.id] = photos.length;
                  photos.add((
                    url: m.url!,
                    caption: (m.body ?? '').isEmpty ? null : m.body,
                  ));
                }

                // items are newest-first; the list is reversed so index 0 sits
                // at the bottom. items[i + 1] is therefore the message *above*
                // (older) and items[i - 1] the one *below* (newer). Pending
                // uploads occupy the indexes below the newest message.
                // Pin the timeline layout to LTR so "mine" always sits on the
                // right and "theirs" on the left in both languages. Text inside
                // each bubble still follows its own content direction.
                return Directionality(
                  textDirection: TextDirection.ltr,
                  child: ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.md, vertical: Space.md),
                  itemCount: items.length + uploads.length,
                  itemBuilder: (_, i) {
                    if (i < uploads.length) {
                      final task = uploads[uploads.length - 1 - i];
                      return Padding(
                        padding: const EdgeInsets.only(top: Space.sm),
                        child: Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: UploadBubble(
                                    key: ValueKey(task.id), task: task),
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    final mi = i - uploads.length;
                    final m = items[mi];
                    final isMine = me != null && m.senderId == me;
                    final older = mi + 1 < items.length ? items[mi + 1] : null;
                    final newer = mi > 0 ? items[mi - 1] : null;

                    // Calls are audit rows from CallLog, shown in the same
                    // timeline as a centred, tappable system line (WhatsApp style).
                    if (m.isCall) {
                      return _CallLogRow(
                        message: m,
                        isMine: isMine,
                        t: t,
                      );
                    }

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
                          counterpartPhotoUrl: peerPhotoUrl,
                          currentUserId: me,
                          myName: myProfile?.fullName ?? t('p4Chat.thread.defaultName'),
                          myPhotoUrl: myProfile?.photoUrl,
                          runEnd: runEnd,
                          t: t,
                          onLongPress: () => _openMessageMenu(m, isMine),
                          onReact: (emoji) => _react(m, emoji),
                          onImageTap: photoIndex.containsKey(m.id)
                              ? () => openPhotoViewer(
                                    context,
                                    photos: photos,
                                    initialIndex: photoIndex[m.id]!,
                                  )
                              : null,
                          onVideoTap: isVideoMessage(m) && m.url != null
                              ? () => openVideoPlayer(
                                    context,
                                    url: m.url!,
                                    caption: (m.body ?? '').isEmpty
                                        ? null
                                        : m.body,
                                  )
                              : null,
                        ),
                      ],
                    );
                  },
                  ),
                );
              },
            ),
          ),
          if (_otherTyping) _TypingBar(name: name, t: t),
          // The input pill keeps a fixed left-to-right layout so typing English
          // in Urdu mode doesn't flip the caret and attachments.
          Directionality(
            textDirection: TextDirection.ltr,
            child: ChatComposer(
              controller: _composer,
              focusNode: _focus,
              enabled: canSend && !_busy,
              sending: _busy,
              readOnly: !canSend && !convoLoading,
              replyTo: _replyTo,
              onChanged: _onComposerChanged,
              onAttach: _openAttachSheet,
              onSend: _send,
              onCancelReply: () => setState(() => _replyTo = null),
              onVoice: _enqueue,
            ),
          ),
        ],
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
    this.counterpartPhotoUrl,
    required this.currentUserId,
    required this.myName,
    this.myPhotoUrl,
    required this.runEnd,
    required this.t,
    required this.onLongPress,
    required this.onReact,
    this.onImageTap,
    this.onVideoTap,
  });

  final ChatMessage message;
  final bool isMine;
  final String counterpartName;
  final String? counterpartPhotoUrl;
  final String? currentUserId;
  final String myName;
  final String? myPhotoUrl;

  /// True on the newest bubble of a run — the one that carries the avatar,
  /// the timestamp and the ticks.
  final bool runEnd;
  final Translate t;
  final VoidCallback onLongPress;
  final ValueChanged<String> onReact;
  final VoidCallback? onImageTap;
  final VoidCallback? onVideoTap;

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
            onVideoTap: onVideoTap,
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
        children: [
          Expanded(child: column),
          const SizedBox(width: Space.sm),
          SizedBox(
            width: _avatarSize,
            child: runEnd
                ? Avatar(
                    name: myName,
                    photoUrl: myPhotoUrl,
                    size: _avatarSize,
                  )
                : null,
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(
          width: _avatarSize,
          child: runEnd
              ? Avatar(
                  name: counterpartName,
                  photoUrl: counterpartPhotoUrl,
                  size: _avatarSize,
                )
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
    this.onVideoTap,
  });

  final ChatMessage message;
  final bool isMine;
  final bool showMeta;
  final Translate t;
  final VoidCallback? onImageTap;
  final VoidCallback? onVideoTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final fg = isMine ? Colors.white : c.text;
    final subFg =
        isMine ? Colors.white.withValues(alpha: 0.7) : c.textMuted;
    final tight = !message.isDeleted &&
        (message.type == MessageType.image || isVideoMessage(message));

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * kBubbleMaxWidthFactor,
      ),
      padding: tight
          ? const EdgeInsets.all(3)
          : const EdgeInsets.fromLTRB(10, 6, 10, 5),
      decoration: chatBubbleDecoration(c, isMine: isMine),
      child: Column(
        crossAxisAlignment:
            isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.replyTo != null)
            _ReplyPreviewBlock(message.replyTo!, isMine: isMine, t: t),
          _content(context, fg, subFg),
          if (showMeta) ...[
            const SizedBox(height: 1),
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
            variant: TypeVariant.small, color: fg);

      case MessageType.image:
        return SizedBox(
          width: kChatMediaThumbWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              PressScale(
                onTap: onImageTap,
                scale: 0.99,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.md),
                  child: SizedBox(
                    width: kChatMediaThumbWidth,
                    height: kChatMediaThumbHeight,
                    child: message.url == null
                        ? _mediaFallback(context, LucideIcons.image)
                        : Image.network(
                            message.url!,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            cacheWidth: kChatMediaThumbWidth.toInt() * 2,
                            loadingBuilder: (ctx, child, progress) =>
                                progress == null
                                    ? child
                                    : _mediaFallback(ctx, LucideIcons.image),
                            errorBuilder: (ctx, _, _) =>
                                _mediaFallback(ctx, LucideIcons.imageOff),
                          ),
                  ),
                ),
              ),
              _caption(fg),
            ],
          ),
        );

      case MessageType.file:
        // `video/*` arrives as FILE (see `messageTypeForMime`), so a video is a
        // file message that gets a poster instead of a document row.
        if (isVideoMessage(message) && message.url != null) {
          return SizedBox(
            width: kChatMediaThumbWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                VideoThumb(
                  key: ValueKey('video-${message.id}'),
                  url: message.url!,
                  onTap: onVideoTap ?? () {},
                ),
                _caption(fg),
              ],
            ),
          );
        }
        return _FileRow(
          icon: LucideIcons.fileText,
          title: t('p4Chat.bubble.document'),
          subtitle: formatBytes(message.sizeBytes),
          fg: fg,
          subFg: subFg,
          caption: message.body,
        );

      case MessageType.voice:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            VoiceNoteBubble(
              message: message,
              isMine: isMine,
              fg: fg,
              subFg: subFg,
            ),
            if ((message.body ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: AppText(message.body!,
                    variant: TypeVariant.body, color: fg),
              ),
          ],
        );

      // Calls are rendered by _CallLogRow before _MessageRow; this is a safe
      // fallback if one ever slips through.
      case MessageType.call:
        return AppText(t('p4Chat.call.incoming'),
            variant: TypeVariant.small, color: subFg);
    }
  }

  Widget _caption(Color fg) {
    if ((message.body ?? '').isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(
          top: Space.xs, left: Space.xs, right: Space.xs),
      child: AppText(message.body!, variant: TypeVariant.small, color: fg),
    );
  }

  Widget _mediaFallback(BuildContext context, IconData icon) {
    final c = context.care;
    return Container(
      width: kChatMediaThumbWidth,
      height: kChatMediaThumbHeight,
      alignment: Alignment.center,
      color: c.surfaceMuted,
      child: Icon(icon, color: c.textMuted, size: 32),
    );
  }

  /// WhatsApp-style meta line: ticks belong to the sender only — the receiver
  /// never sees them (their own `readAt` would be misleading here). Mine gets
  /// single → double as the counterpart reads; theirs shows just the time.
  Widget _meta(Color subFg) {
    final time = message.createdAt == null ? '' : clockTime(message.createdAt!);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment:
          isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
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
            size: 11,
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
            MessageType.call => t('p4Chat.call.incoming'),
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

/// A document attachment line inside a bubble.
class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.fg,
    required this.subFg,
    this.caption,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Color fg;
  final Color subFg;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: fg),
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
    this.inset = Space.xl,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  /// Horizontal inset — smaller inside [showAppSheet], which already pads.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final color = danger ? c.feedback('danger600') : c.text;
    final tint = danger ? c.dangerSoft : c.brand(50);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: inset, vertical: Space.sm + 2),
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

/// A call shown inline in the chat timeline. Caller sees outgoing, the other
/// party sees incoming / missed / declined; a connected call carries mm:ss.
class _CallLogRow extends StatelessWidget {
  const _CallLogRow({
    required this.message,
    required this.isMine,
    required this.t,
  });

  final ChatMessage message;
  final bool isMine;
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final status = message.callStatus ?? '';
    final statusKey = isMine
        ? 'p4Chat.call.outgoing'
        : status == 'MISSED'
            ? 'p4Chat.call.missed'
            : status == 'REJECTED'
                ? 'p4Chat.call.rejected'
                : 'p4Chat.call.incoming';
    final icon = isMine
        ? LucideIcons.phoneOutgoing
        : status == 'MISSED'
            ? LucideIcons.phoneMissed
            : status == 'REJECTED'
                ? LucideIcons.phoneOff
                : LucideIcons.phoneIncoming;
    final missed = !isMine && (status == 'MISSED' || status == 'REJECTED');
    final color = missed ? c.danger : c.textMuted;
    final dur = message.durationSec;
    final label = StringBuffer(t(statusKey));
    if (status == 'ENDED' && dur != null) {
      final mm = (dur ~/ 60).toString().padLeft(2, '0');
      final ss = (dur % 60).toString().padLeft(2, '0');
      label.write(' · $mm:$ss');
    }
    final time = message.createdAt == null ? '' : clockTime(message.createdAt!);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: Space.md, vertical: Space.xs + 2),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: Space.xs),
              AppText(label.toString(),
                  variant: TypeVariant.caption, color: color),
              if (time.isNotEmpty) ...[
                const SizedBox(width: Space.xs),
                AppText(time,
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                    numeric: true),
              ],
            ],
          ),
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
              padding: const EdgeInsets.symmetric(vertical: Space.xs + 2),
              child: Skeleton(
                  height: 42, width: 190 - (i * 12).toDouble(), radius: 18),
            ),
          ),
      ],
    );
  }
}
