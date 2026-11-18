import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_error.dart';
import '../../customer/domain/pagination.dart';
import '../domain/chat_models.dart';

/// A file the user picked (image/file/voice) ready for the chunked upload.
/// Built by the UI from an `image_picker` XFile or `file_picker` PlatformFile.
class PickedMedia {
  const PickedMedia({
    required this.bytes,
    required this.filename,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String filename;
  final String mimeType;

  int get totalBytes => bytes.length;

  /// Bytes of chunk [index] (the last one is short; an empty file yields one
  /// empty chunk so index 0 always exists).
  Uint8List chunkAt(int index) {
    final start = index * ChatApi.chunkSize;
    if (start >= totalBytes) return Uint8List(0);
    final end = start + ChatApi.chunkSize;
    return bytes.sublist(start, end < totalBytes ? end : totalBytes);
  }
}

/// The result of toggling a reaction.
typedef ReactionResult = ({bool ok, String action});

/// What the server already holds for an upload session — the answer to "what's
/// left to send?" after a pause, a dropped connection or an app restart.
typedef UploadProgress = ({
  int receivedBytes,
  int totalBytes,
  List<int> receivedIndexes,
});

/// Thin client over the booking-scoped chat + conversation endpoints
/// (`docs/p4-contracts.md` §2). Bound to the active role's token-refreshing Dio
/// (paths are relative to the base URL which already ends in `/api/v1`).
class ChatApi {
  ChatApi(this._dio);
  final Dio _dio;

  /// Max bytes per upload chunk (contract: ≤ 2 MiB).
  static const int chunkSize = 2 * 1024 * 1024;

  // ---- Conversations -------------------------------------------------------

  /// GET /chat/conversations → most-recent-first.
  Future<List<Conversation>> listConversations() => _call(() async {
        final res = await _dio.get<List<dynamic>>('/chat/conversations');
        return (res.data ?? const [])
            .map((e) => Conversation.fromJson(e as Map<String, dynamic>))
            .toList(growable: false);
      });

  /// Existing caregiver portrait from the public directory. Used as a fallback
  /// when an older account has the photo on the caregiver profile but not yet
  /// mirrored onto the generic user photo key the chat summary reads.
  Future<String?> caregiverPhotoUrl(String caregiverId) => _call(() async {
        final res =
            await _dio.get<Map<String, dynamic>>('/caregivers/$caregiverId');
        return res.data?['photoUrl'] as String?;
      });

  /// GET /chat/conversations/:counterpartUserId/messages → newest-first page,
  /// every booking shared with that person (each message carries its bookingId).
  Future<Paginated<ChatMessage>> conversationMessages(
    String counterpartUserId, {
    int page = 1,
    int limit = 50,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/chat/conversations/$counterpartUserId/messages',
          queryParameters: {'page': page, 'limit': limit},
        );
        return Paginated.fromJson(res.data!, ChatMessage.fromJson);
      });

  /// PATCH /chat/conversations/:counterpartUserId/read → `{ updated }`.
  Future<int> markConversationRead(String counterpartUserId) => _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/chat/conversations/$counterpartUserId/read',
        );
        return (res.data?['updated'] as num?)?.toInt() ?? 0;
      });

  // ---- Booking-scoped messages ---------------------------------------------

  /// GET /bookings/:bookingId/messages → newest-first page.
  Future<Paginated<ChatMessage>> bookingMessages(
    String bookingId, {
    int page = 1,
    int limit = 50,
  }) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '/bookings/$bookingId/messages',
          queryParameters: {'page': page, 'limit': limit},
        );
        return Paginated.fromJson(res.data!, ChatMessage.fromJson);
      });

  /// POST /bookings/:bookingId/messages → the created message.
  Future<ChatMessage> sendMessage(
    String bookingId,
    String body, {
    String? replyToId,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/bookings/$bookingId/messages',
          data: {
            'body': body,
            'replyToId': ?replyToId,
          },
        );
        return ChatMessage.fromJson(res.data!);
      });

  /// PATCH /bookings/:bookingId/messages/read → `{ updated }`.
  Future<int> markBookingRead(String bookingId) => _call(() async {
        final res = await _dio.patch<Map<String, dynamic>>(
          '/bookings/$bookingId/messages/read',
        );
        return (res.data?['updated'] as num?)?.toInt() ?? 0;
      });

  /// POST /bookings/:bookingId/messages/:messageId/reactions → toggle.
  Future<ReactionResult> reactToMessage(
    String bookingId,
    String messageId,
    String emoji,
  ) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/bookings/$bookingId/messages/$messageId/reactions',
          data: {'emoji': emoji},
        );
        final d = res.data ?? const {};
        return (
          ok: d['ok'] == true,
          action: d['action'] as String? ?? 'added',
        );
      });

  /// DELETE /bookings/:bookingId/messages/:messageId → the tombstone message.
  Future<ChatMessage> deleteMessage(String bookingId, String messageId) =>
      _call(() async {
        final res = await _dio.delete<Map<String, dynamic>>(
          '/bookings/$bookingId/messages/$messageId',
        );
        return ChatMessage.fromJson(res.data!);
      });

  // ---- Media (resumable chunked upload) ------------------------------------
  //
  // Flow (contract §2c). Each step is its own method so the UI can drive a
  // pausable / resumable / cancellable upload:
  //   1. POST   …/media/uploads           {filename,mimeType,totalBytes} → uploadId
  //   2. PUT    …/uploads/:id/chunks/:i   multipart field `chunk`, 0..N
  //   3. GET    …/uploads/:id             → receivedBytes + receivedIndexes
  //   4. POST   …/uploads/:id/complete    {body?,replyToId?} → the Message
  //   5. DELETE …/uploads/:id             → abandon the session
  // Sessions live in Redis with a TTL (default 2h), so a long pause can expire
  // one; callers treat 404/410 as "start a fresh session".

  String _uploadBase(String bookingId) =>
      '/bookings/$bookingId/media/uploads';

  /// How many ≤[chunkSize] chunks [totalBytes] splits into (at least one, so
  /// the empty-file edge case still sends chunk 0).
  static int chunkCountFor(int totalBytes) =>
      totalBytes <= 0 ? 1 : ((totalBytes + chunkSize - 1) ~/ chunkSize);

  /// 1. Opens an upload session. Accepted types/sizes are validated here, so a
  /// rejected file fails before any bytes go out.
  Future<({String uploadId, int totalBytes})> initUpload(
    String bookingId, {
    required String filename,
    required String mimeType,
    required int totalBytes,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          _uploadBase(bookingId),
          data: {
            'filename': filename,
            'mimeType': mimeType,
            'totalBytes': totalBytes,
          },
        );
        final d = res.data!;
        return (
          uploadId: d['uploadId'] as String,
          totalBytes: (d['totalBytes'] as num?)?.toInt() ?? totalBytes,
        );
      });

  /// 2. Sends one chunk. Idempotent by index — a re-PUT overwrites, which is
  /// what makes pause / resume / retry safe. Pass a [cancelToken] to abort the
  /// request in flight.
  Future<({int receivedBytes, int totalBytes})> putChunk(
    String bookingId,
    String uploadId,
    int index,
    List<int> chunk, {
    CancelToken? cancelToken,
    void Function(int sent, int total)? onProgress,
  }) =>
      _call(() async {
        final form = FormData.fromMap({
          'chunk': MultipartFile.fromBytes(
            chunk,
            filename: 'chunk_$index',
            contentType: DioMediaType('application', 'octet-stream'),
          ),
        });
        final res = await _dio.put<Map<String, dynamic>>(
          '${_uploadBase(bookingId)}/$uploadId/chunks/$index',
          data: form,
          cancelToken: cancelToken,
          onSendProgress: onProgress,
        );
        final d = res.data ?? const {};
        return (
          receivedBytes: (d['receivedBytes'] as num?)?.toInt() ?? 0,
          totalBytes: (d['totalBytes'] as num?)?.toInt() ?? 0,
        );
      });

  /// 3. What the server already holds — used on resume to skip chunks that
  /// landed before the pause / disconnect.
  Future<UploadProgress> uploadProgress(String bookingId, String uploadId) =>
      _call(() async {
        final res = await _dio.get<Map<String, dynamic>>(
          '${_uploadBase(bookingId)}/$uploadId',
        );
        final d = res.data ?? const {};
        return (
          receivedBytes: (d['receivedBytes'] as num?)?.toInt() ?? 0,
          totalBytes: (d['totalBytes'] as num?)?.toInt() ?? 0,
          receivedIndexes: ((d['receivedIndexes'] as List?) ?? const [])
              .map((e) => (e as num).toInt())
              .toList(growable: false),
        );
      });

  /// 4. Assembles the chunks and creates the chat message. Needs a contiguous
  /// 0..N run whose combined size equals `totalBytes`.
  Future<ChatMessage> completeUpload(
    String bookingId,
    String uploadId, {
    String? caption,
    String? replyToId,
  }) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '${_uploadBase(bookingId)}/$uploadId/complete',
          data: {
            if (caption != null && caption.isNotEmpty) 'body': caption,
            'replyToId': ?replyToId,
          },
        );
        return ChatMessage.fromJson(res.data!);
      });

  /// 5. Abandons a session (cancel), freeing the server-side buffer.
  Future<void> abandonUpload(String bookingId, String uploadId) =>
      _call(() async {
        await _dio.delete<Map<String, dynamic>>(
          '${_uploadBase(bookingId)}/$uploadId',
        );
      });

  /// Convenience: the whole flow in one call, no progress reporting. The chat
  /// thread drives the stepwise methods instead (see `ChatUploads`).
  Future<ChatMessage> uploadMedia(
    String bookingId,
    PickedMedia media, {
    String? caption,
    String? replyToId,
  }) async {
    final init = await initUpload(
      bookingId,
      filename: media.filename,
      mimeType: media.mimeType,
      totalBytes: media.totalBytes,
    );
    final count = chunkCountFor(media.totalBytes);
    for (var i = 0; i < count; i++) {
      await putChunk(bookingId, init.uploadId, i, media.chunkAt(i));
    }
    return completeUpload(
      bookingId,
      init.uploadId,
      caption: caption,
      replyToId: replyToId,
    );
  }

  // ---- Helpers -------------------------------------------------------------

  Future<T> _call<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on DioException catch (e) {
      final err = e.error;
      if (err is ApiError) throw err;
      throw ApiError(e.response?.statusCode ?? 0, _message(e));
    }
  }

  String _message(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      final m = data['message'];
      return m is List ? m.join(', ') : m.toString();
    }
    return e.message ?? kNetworkErrorMessage;
  }
}
