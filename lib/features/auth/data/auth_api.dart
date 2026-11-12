import 'package:dio/dio.dart';
import '../../../core/network/api_error.dart';
import '../domain/app_role.dart';
import '../domain/me.dart';
import '../domain/token_pair.dart';

/// Thin client over the auth + identity endpoints. Unwraps [DioException] into
/// [ApiError] so callers (the auth controller) see a uniform error.
///
/// Auth endpoints (`/auth/*`) are role-agnostic; `getMe` is role-scoped and
/// must be called on the Dio bound to that role's session.
class AuthApi {
  AuthApi(this._dio);
  final Dio _dio;

  Future<void> otpRequest(String phone) =>
      _call(() => _dio.post('/auth/otp/request', data: {'phone': phone}));

  Future<TokenPair> otpVerify(String phone, String code, {String? audience}) =>
      _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/auth/otp/verify',
          data: {
            'phone': phone,
            'code': code,
            'audience': ?audience,
          },
        );
        return TokenPair.fromJson(res.data!);
      });

  Future<void> signup({
    required String phone,
    required String fullName,
    String? email,
    required AppRole role,
  }) =>
      _call(() => _dio.post('/auth/signup', data: {
            'phone': phone,
            'fullName': fullName,
            if (email != null && email.isNotEmpty) 'email': email,
            'role': role.apiValue,
          }));

  Future<TokenPair> signupVerify(String phone, String code) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/auth/signup/verify',
          data: {'phone': phone, 'code': code},
        );
        return TokenPair.fromJson(res.data!);
      });

  Future<TokenPair> refresh(String refreshToken) => _call(() async {
        final res = await _dio.post<Map<String, dynamic>>(
          '/auth/refresh',
          data: {'refreshToken': refreshToken},
        );
        return TokenPair.fromJson(res.data!);
      });

  Future<void> logout(String refreshToken) =>
      _call(() => _dio.post('/auth/logout', data: {'refreshToken': refreshToken}));

  // `GET /customer/me` works for ANY role (it reports the user + whether a
  // caregiver profile exists); there is no `/caregiver/me` route on the backend.
  Future<Me> getMe(AppRole role) => _call(() async {
        final res = await _dio.get<Map<String, dynamic>>('/customer/me');
        return Me.fromJson(res.data!);
      });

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
