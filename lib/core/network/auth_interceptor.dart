import 'dart:io';
import 'package:dio/dio.dart';
import '../session/jwt.dart';
import '../session/session_store.dart';
import '../util/time_format.dart';
import 'api_error.dart';

/// Dio interceptor replicating the RN token-refresh contract
/// (`carenative/src/api/http.ts`):
///
/// * Preemptively refreshes an expired/near-expiry access token before non-auth
///   requests, sharing one in-flight refresh across concurrent requests.
/// * Reactively refreshes once on an auth-token 401 and retries.
/// * Business 401s (check-in / checkout / OTP / webhook) are passed through.
/// * Network / timeout / 5xx on refresh keep the session; only 401/403 clears it.
///
/// Errors surface as [DioException] with `.error` set to an [ApiError].
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this.store, this.refreshDio);

  final SessionStore store;
  /// A separate Dio (no auth interceptor) used only for `/auth/refresh`.
  final Dio refreshDio;

  Future<bool>? _refreshing;

  /// 401 messages that are business validation errors, not auth-token failures.
  /// An API-key/gateway rejection is a build/config problem, never a reason to
  /// delete the user's tokens — doing so made every cold start look like a
  /// logout when the key was missing from a build.
  static final _business401 = RegExp(
      r'check[-_]?in|checkout|otp|webhook|api[-_ ]?(access[-_ ]?)?key',
      caseSensitive: false);

  static bool _isAuthTokenError(int status, String message) =>
      status == 401 && !_business401.hasMatch(message);

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.data is FormData) {
      options.sendTimeout = const Duration(seconds: 60);
      options.receiveTimeout = const Duration(seconds: 60);
    }

    final isAuthPath = options.path.startsWith('/auth/');
    if (!isAuthPath) {
      final s = store.get();
      if (s != null && isTokenExpired(s.accessToken, skewSeconds: 30)) {
        await refresh();
      }
    }
    final token = store.get()?.accessToken;
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  void onResponse(
      Response<dynamic> response, ResponseInterceptorHandler handler) {
    ServerClock.capture(response.headers.value('date'));
    handler.next(response);
  }

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    ServerClock.capture(err.response?.headers.value('date'));
    final ro = err.requestOptions;

    // The backend runs on a free tier that parks the dyno when idle. The first
    // request after a pause can time out or return 503 while it wakes. Retry an
    // idempotent GET once so a cold start never looks like "server unreachable"
    // to the user. Non-GET requests are never auto-retried (uploads/payments).
    final coldBlip =
        _isConnectionError(err) || err.response?.statusCode == 503;
    if (coldBlip && ro.method == 'GET' && ro.extra['__coldRetry'] != true) {
      try {
        final retried = await refreshDio.fetch(ro.copyWith(
          extra: {...ro.extra, '__coldRetry': true},
        ));
        return handler.resolve(retried);
      } on DioException catch (_) {
        // Fall through to the normal error mapping below.
      }
    }

    if (_isConnectionError(err)) {
      return handler.reject(err.copyWith(error: networkError));
    }

    final status = err.response?.statusCode ?? 0;
    final message = _messageOf(err.response);
    final canRetry = status == 401 &&
        store.get()?.refreshToken != null &&
        !ro.path.startsWith('/auth/') &&
        ro.extra['__retried'] != true;

    if (canRetry && _isAuthTokenError(status, message)) {
      final ok = await refresh();
      if (ok) {
        try {
          final retried = await _retry(ro);
          return handler.resolve(retried);
        } on DioException catch (e) {
          return handler.reject(e.copyWith(error: _toApiError(e)));
        }
      }
      // Refresh failed. If the store was cleared (true 401/403), surface the
      // auth error; otherwise it was a network/5xx blip — keep session, report
      // a network error (never log the user out on a blip).
      if (store.get() == null) {
        return handler.reject(err.copyWith(error: ApiError(status, message)));
      }
      return handler.reject(err.copyWith(error: networkError));
    }

    // Business 401 or any other error.
    return handler.reject(err.copyWith(error: _toApiError(err)));
  }

  Future<Response<dynamic>> _retry(RequestOptions ro) {
    final token = store.get()?.accessToken;
    final headers = Map<String, dynamic>.from(ro.headers);
    if (token != null) headers['Authorization'] = 'Bearer $token';
    return refreshDio.fetch(ro.copyWith(
      headers: headers,
      extra: {...ro.extra, '__retried': true},
    ));
  }

  /// Public so the realtime socket can ask for a fresh access token when the
  /// gateway reports an expired/rejected handshake. Shares the same in-flight
  /// refresh as REST requests, so tokens are never rotated twice at once.
  Future<bool> refresh() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final current = store.get();
    if (current == null) return false;
    try {
      final res = await refreshDio.post<dynamic>(
        '/auth/refresh',
        data: {'refreshToken': current.refreshToken},
        options: Options(
          receiveTimeout: const Duration(seconds: 45),
          sendTimeout: const Duration(seconds: 45),
        ),
      );
      final data = res.data;
      if (data is Map &&
          data['accessToken'] is String &&
          data['refreshToken'] is String) {
        await store.set(current.copyWith(
          accessToken: data['accessToken'] as String,
          refreshToken: data['refreshToken'] as String,
        ));
        return true;
      }
      return false;
    } on DioException catch (e) {
      final s = e.response?.statusCode;
      // ONLY an explicit rejection clears the session. Network / timeout / 5xx
      // keep it, so a blip or cold start never logs the user out.
      if (s == 401 || s == 403) {
        // Another request may have rotated it meanwhile.
        if (store.get()?.refreshToken == current.refreshToken) {
          await store.clear();
        }
      }
      return false;
    }
  }

  ApiError _toApiError(DioException e) {
    if (_isConnectionError(e)) return networkError;
    final res = e.response;
    final status = res?.statusCode ?? 0;
    final data = res?.data;
    final code = data is Map && data['code'] is String
        ? data['code'] as String
        : null;
    final details = data is Map && data['details'] is Map
        ? Map<String, dynamic>.from(data['details'] as Map)
        : null;
    return ApiError(status, _messageOf(res), code: code, details: details);
  }

  static bool _isConnectionError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return true;
      case DioExceptionType.unknown:
        return e.error is SocketException;
      default:
        return false;
    }
  }

  /// Parses the NestJS AllExceptionsFilter shape: `{ message: string | string[] }`.
  static String _messageOf(Response<dynamic>? res) {
    // Free-plan quota / proxy rate limit. A raw "429" or an HTML body is not
    // useful to the user, so surface a clear, actionable message instead.
    if (res?.statusCode == 429) {
      return 'Daily free limit reached. Please try again later.';
    }
    final data = res?.data;
    if (data is Map) {
      final m = data['message'];
      if (m is List) return m.join(', ');
      if (m is String && m.isNotEmpty) return m;
    }
    return res?.statusMessage ?? 'Request failed';
  }
}
