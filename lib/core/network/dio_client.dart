import 'package:dio/dio.dart';
import '../config/env.dart';
import '../session/session_store.dart';
import 'auth_interceptor.dart';
import 'mock_interceptor.dart';

/// Builds a [Dio] bound to one role's [SessionStore], with the auth/token-refresh
/// interceptor wired in. `adapter` is for tests (a fake HTTP adapter).
Dio createDio(SessionStore store, {HttpClientAdapter? adapter}) {
  final base = BaseOptions(
    baseUrl: Env.apiBaseUrl,
    connectTimeout: const Duration(seconds: 25),
    receiveTimeout: const Duration(seconds: 25),
    sendTimeout: const Duration(seconds: 25),
    contentType: Headers.jsonContentType,
    headers: {
      'ngrok-skip-browser-warning': '1',
      // Backend's shared API access gate (no-op when unset).
      if (Env.apiAccessKey.isNotEmpty) 'x-api-key': Env.apiAccessKey,
    },
  );

  final dio = Dio(base);
  // Separate client for /auth/refresh so refreshing never re-enters the
  // auth interceptor (no recursion).
  final refreshDio = Dio(base);

  if (adapter != null) {
    dio.httpClientAdapter = adapter;
    refreshDio.httpClientAdapter = adapter;
  }

  // UI-redesign fixtures (--dart-define=MOCK_DATA=true). Added first so a
  // mocked call is resolved before the auth interceptor can refresh a token.
  if (Env.mockData) dio.interceptors.add(MockInterceptor());
  dio.interceptors.add(AuthInterceptor(store, refreshDio));
  return dio;
}
