import 'package:flutter/foundation.dart';

import '../data/chat_api.dart';
import 'chat_models.dart';

/// Where an outgoing media upload is in its life.
enum UploadStatus {
  /// Chunks are going out.
  uploading,

  /// Held by the user; the server still holds every chunk sent so far.
  paused,

  /// Every chunk is in; waiting for the server to assemble + create the message.
  completing,

  /// The server created the message. We keep the task (rendering the confirmed
  /// [confirmedMessage] as a normal bubble) until the refreshed message list
  /// actually contains it, so the image never blinks out in between.
  confirming,

  /// Something went wrong. The task stays so the user can retry or dismiss it.
  failed,
}

/// One outgoing media message being uploaded chunk by chunk.
///
/// The bytes stay on the task so a paused upload can resume without re-picking
/// the file, and the task lives in an app-scoped provider so scrolling the
/// thread (which disposes bubble widgets) never loses progress.
@immutable
class UploadTask {
  const UploadTask({
    required this.id,
    required this.bookingId,
    required this.counterpartUserId,
    required this.media,
    required this.status,
    this.caption,
    this.replyToId,
    this.uploadId,
    this.sentBytes = 0,
    this.nextIndex = 0,
    this.error,
    this.confirmedMessage,
  });

  /// Local id (not the server's `uploadId`).
  final String id;
  final String bookingId;

  /// Which thread this belongs to, so the queue can refresh the right messages.
  final String counterpartUserId;
  final PickedMedia media;
  final UploadStatus status;
  final String? caption;
  final String? replyToId;

  /// The server-side session id, null until the session is opened.
  final String? uploadId;

  /// Bytes the server has acknowledged.
  final int sentBytes;

  /// The first chunk index that still has to go out.
  final int nextIndex;
  final String? error;

  /// The authoritative message the server returned from `completeUpload`.
  /// Present only in [UploadStatus.confirming]; the thread renders it as a
  /// regular bubble until the refreshed list contains the same id.
  final ChatMessage? confirmedMessage;

  String get filename => media.filename;
  String get mimeType => media.mimeType;
  Uint8List get bytes => media.bytes;
  int get totalBytes => media.totalBytes;
  int get chunkCount => ChatApi.chunkCountFor(totalBytes);

  /// 0..1, clamped — the determinate progress shown over the thumbnail.
  double get progress {
    if (totalBytes <= 0) return status == UploadStatus.completing ? 1 : 0;
    final v = sentBytes / totalBytes;
    return v < 0 ? 0 : (v > 1 ? 1 : v);
  }

  bool get isImage => mimeType.startsWith('image/');
  bool get isVideo => mimeType.startsWith('video/');
  bool get isAudio => mimeType.startsWith('audio/');

  /// The bubble shape this upload will become once the server creates it
  /// (`messageTypeForMime`: `image/*`→IMAGE, `audio/*`→VOICE, else FILE).
  MessageType get kind => isImage
      ? MessageType.image
      : (isAudio ? MessageType.voice : MessageType.file);

  UploadTask copyWith({
    UploadStatus? status,
    String? uploadId,
    bool clearUploadId = false,
    int? sentBytes,
    int? nextIndex,
    String? error,
    bool clearError = false,
    ChatMessage? confirmedMessage,
  }) =>
      UploadTask(
        id: id,
        bookingId: bookingId,
        counterpartUserId: counterpartUserId,
        media: media,
        status: status ?? this.status,
        caption: caption,
        replyToId: replyToId,
        uploadId: clearUploadId ? null : (uploadId ?? this.uploadId),
        sentBytes: sentBytes ?? this.sentBytes,
        nextIndex: nextIndex ?? this.nextIndex,
        error: clearError ? null : (error ?? this.error),
        confirmedMessage: confirmedMessage ?? this.confirmedMessage,
      );
}
