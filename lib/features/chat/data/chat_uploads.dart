import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_error.dart';
import '../domain/upload_task.dart';
import 'chat_api.dart';
import 'chat_providers.dart';

/// Statuses that mean "the server has forgotten this session" — the Redis TTL
/// lapsed, or it was abandoned. The only recovery is a fresh session.
const _staleSession = {404, 410};

/// The app-scoped queue of outgoing media uploads.
///
/// Each task is driven chunk by chunk so the thread can show determinate
/// progress and offer pause / resume / cancel. The provider is kept alive
/// (never auto-disposed) so a paused upload survives scrolling, a rebuild, and
/// even leaving and re-entering the thread.
///
/// Resume is real, not restart-from-zero: chunk PUTs are idempotent by index
/// and `GET …/uploads/:id` reports `receivedIndexes`, so on resume the queue
/// asks the server what it already holds and continues from the first missing
/// index. Only an expired session (404/410) forces a full re-send.
class ChatUploads extends Notifier<List<UploadTask>> {
  @override
  List<UploadTask> build() {
    ref.onDispose(() {
      for (final t in _tokens.values) {
        t.cancel('disposed');
      }
      _tokens.clear();
      _driving.clear();
    });
    return const [];
  }

  /// In-flight chunk request per task, so pause / cancel can abort immediately
  /// instead of waiting out a 2 MiB PUT.
  final _tokens = <String, CancelToken>{};

  /// Task ids with a running driver loop — stops a double `resume()` from
  /// sending the same chunk twice.
  final _driving = <String>{};

  var _seq = 0;

  ChatApi get _api => ref.read(chatApiProvider);

  UploadTask? _task(String id) {
    for (final t in state) {
      if (t.id == id) return t;
    }
    return null;
  }

  void _patch(String id, UploadTask Function(UploadTask) f) {
    state = [
      for (final t in state)
        if (t.id == id) f(t) else t,
    ];
  }

  void _remove(String id) {
    _tokens.remove(id)?.cancel('removed');
    state = [
      for (final t in state)
        if (t.id != id) t,
    ];
  }

  /// Retire a confirmed upload once (and only once) the authoritative message
  /// list contains its server id. This is a local provider read on a short
  /// bounded interval — no extra network requests — and the thread de-dupes by
  /// message id, so removing a fraction late can never show two bubbles.
  Future<void> _retireWhenVisible({
    required String taskId,
    required String counterpartUserId,
    required String messageId,
  }) async {
    for (var attempt = 0; attempt < 40; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!state.any((x) => x.id == taskId)) return; // already gone
      final items = ref
          .read(conversationMessagesProvider(counterpartUserId))
          .asData
          ?.value
          .items;
      if (items != null && items.any((m) => m.id == messageId)) {
        _remove(taskId);
        return;
      }
    }
    // Fallback: never strand a bridge task if the refetch never surfaces the
    // message (e.g. the thread was left before it completed).
    if (state.any((x) => x.id == taskId)) _remove(taskId);
  }

  // ---- Public API -----------------------------------------------------------

  /// Queues [media] for [bookingId] and starts uploading. Returns the local
  /// task id.
  String enqueue({
    required String bookingId,
    required String counterpartUserId,
    required PickedMedia media,
    String? caption,
    String? replyToId,
  }) {
    final id = 'up_${DateTime.now().microsecondsSinceEpoch}_${_seq++}';
    state = [
      ...state,
      UploadTask(
        id: id,
        bookingId: bookingId,
        counterpartUserId: counterpartUserId,
        media: media,
        status: UploadStatus.uploading,
        caption: (caption == null || caption.isEmpty) ? null : caption,
        replyToId: replyToId,
      ),
    ];
    _drive(id);
    return id;
  }

  /// Holds an upload after the chunk in flight is aborted. Everything the
  /// server already acknowledged stays, so resuming picks up where this left.
  void pause(String id) {
    final t = _task(id);
    if (t == null || t.status != UploadStatus.uploading) return;
    _patch(id, (x) => x.copyWith(status: UploadStatus.paused));
    _tokens.remove(id)?.cancel('paused');
  }

  /// Resumes a paused (or failed) upload, re-syncing with the server first.
  Future<void> resume(String id) async {
    final t = _task(id);
    if (t == null) return;
    if (t.status != UploadStatus.paused && t.status != UploadStatus.failed) {
      return;
    }
    _patch(id, (x) => x.copyWith(status: UploadStatus.uploading, clearError: true));
    await _sync(id);
    _drive(id);
  }

  /// Drops the upload and tells the server to forget the session.
  void cancel(String id) {
    final t = _task(id);
    if (t == null) return;
    final bookingId = t.bookingId;
    final uploadId = t.uploadId;
    _remove(id);
    if (uploadId != null) {
      // Best-effort: the session expires on its own if this never lands.
      _api.abandonUpload(bookingId, uploadId).catchError((_) {});
    }
  }

  /// Removes a failed task without touching the server (the user gave up).
  void dismiss(String id) => _remove(id);

  /// The pending uploads belonging to a conversation's bookings, oldest first.
  List<UploadTask> forBookings(Iterable<String> bookingIds) {
    final ids = bookingIds.toSet();
    return [
      for (final t in state)
        if (ids.contains(t.bookingId)) t,
    ];
  }

  // ---- The driver -----------------------------------------------------------

  /// Asks the server which chunks it already holds and moves the cursor to the
  /// first missing index. A lapsed session resets the task to a fresh start.
  Future<void> _sync(String id) async {
    final t = _task(id);
    if (t == null || t.uploadId == null) return;
    try {
      final p = await _api.uploadProgress(t.bookingId, t.uploadId!);
      final next = _contiguousRun(p.receivedIndexes);
      final sent = next * ChatApi.chunkSize;
      _patch(
        id,
        (x) => x.copyWith(
          nextIndex: next,
          sentBytes: sent > x.totalBytes ? x.totalBytes : sent,
        ),
      );
    } on ApiError catch (e) {
      if (_staleSession.contains(e.status)) {
        _patch(
          id,
          (x) => x.copyWith(clearUploadId: true, nextIndex: 0, sentBytes: 0),
        );
      }
      // Any other failure is left to the chunk loop, which reports it properly.
    }
  }

  /// `complete` needs a contiguous 0..N run, so progress is the length of the
  /// run starting at 0 — a gap means everything after it must go again.
  static int _contiguousRun(List<int> receivedIndexes) {
    final have = receivedIndexes.toSet();
    var n = 0;
    while (have.contains(n)) {
      n++;
    }
    return n;
  }

  Future<void> _drive(String id) async {
    if (_driving.contains(id)) return;
    _driving.add(id);
    try {
      while (true) {
        final t = _task(id);
        if (t == null || t.status != UploadStatus.uploading) return;

        // 1. Open the session on first run (or after it went stale).
        if (t.uploadId == null) {
          try {
            final init = await _api.initUpload(
              t.bookingId,
              filename: t.filename,
              mimeType: t.mimeType,
              totalBytes: t.totalBytes,
            );
            _patch(
              id,
              (x) => x.copyWith(
                uploadId: init.uploadId,
                nextIndex: 0,
                sentBytes: 0,
              ),
            );
          } catch (e) {
            _fail(id, e);
            return;
          }
          continue;
        }

        // 2. Every chunk is in → assemble into a message.
        if (t.nextIndex >= t.chunkCount) {
          _patch(id, (x) => x.copyWith(status: UploadStatus.completing));
          try {
            final created = await _api.completeUpload(
              t.bookingId,
              t.uploadId!,
              caption: t.caption,
              replyToId: t.replyToId,
            );
            // Bridge the optimistic thumbnail to the server-backed bubble:
            // keep the task alive rendering `created` until the refreshed list
            // contains it. Removing immediately used to blank the image for
            // several seconds while the refetch was in flight.
            _patch(
              id,
              (x) => x.copyWith(
                status: UploadStatus.confirming,
                confirmedMessage: created,
              ),
            );
            ref.invalidate(
                conversationMessagesProvider(t.counterpartUserId));
            ref.invalidate(conversationsProvider);
            _retireWhenVisible(
              taskId: id,
              counterpartUserId: t.counterpartUserId,
              messageId: created.id,
            );
          } on ApiError catch (e) {
            if (_staleSession.contains(e.status)) {
              // Session lapsed between the last chunk and complete.
              _patch(
                id,
                (x) => x.copyWith(
                  status: UploadStatus.uploading,
                  clearUploadId: true,
                  nextIndex: 0,
                  sentBytes: 0,
                ),
              );
              continue;
            }
            _fail(id, e);
          } catch (e) {
            _fail(id, e);
          }
          return;
        }

        // 3. Send the next chunk.
        final token = CancelToken();
        _tokens[id] = token;
        final index = t.nextIndex;
        final base = index * ChatApi.chunkSize;
        final chunk = t.media.chunkAt(index);
        final chunkLen = chunk.length;
        try {
          await _api.putChunk(
            t.bookingId,
            t.uploadId!,
            index,
            chunk,
            cancelToken: token,
            onProgress: (sent, total) {
              // Live progress inside the chunk, capped at the chunk's end so a
              // multipart envelope bigger than the payload can't overshoot.
              if (total <= 0) return;
              final within = (sent / total * chunkLen).round();
              final value = base + (within > chunkLen ? chunkLen : within);
              if (_task(id)?.status != UploadStatus.uploading) return;
              _patch(
                id,
                (x) => x.sentBytes >= value
                    ? x
                    : x.copyWith(
                        sentBytes:
                            value > x.totalBytes ? x.totalBytes : value),
              );
            },
          );
          if (token.isCancelled) return;
          final done = (index + 1) * ChatApi.chunkSize;
          _patch(
            id,
            (x) => x.copyWith(
              nextIndex: index + 1,
              sentBytes: done > x.totalBytes ? x.totalBytes : done,
            ),
          );
        } on ApiError catch (e) {
          if (token.isCancelled) return; // paused or cancelled by the user
          if (_staleSession.contains(e.status)) {
            _patch(
              id,
              (x) =>
                  x.copyWith(clearUploadId: true, nextIndex: 0, sentBytes: 0),
            );
            continue;
          }
          _fail(id, e);
          return;
        } catch (e) {
          if (token.isCancelled) return;
          _fail(id, e);
          return;
        } finally {
          if (_tokens[id] == token) _tokens.remove(id);
        }
      }
    } finally {
      _driving.remove(id);
    }
  }

  void _fail(String id, Object e) {
    if (_task(id) == null) return;
    _patch(
      id,
      (x) => x.copyWith(
        status: UploadStatus.failed,
        error: e is ApiError ? e.message : '',
      ),
    );
  }
}

/// The single outgoing-media queue. Kept alive so paused uploads outlive the
/// thread screen.
final chatUploadsProvider =
    NotifierProvider<ChatUploads, List<UploadTask>>(ChatUploads.new);
