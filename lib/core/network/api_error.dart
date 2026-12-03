/// Error thrown by the API layer. `status` is the HTTP status, or `0` when the
/// server could not be reached (network drop / timeout).
class ApiError implements Exception {
  const ApiError(this.status, this.message, {this.code, this.details});
  final int status;
  final String message;
  final String? code;
  final Map<String, dynamic>? details;

  @override
  String toString() =>
      code == null ? 'ApiError($status, $message)' : 'ApiError($status, $code: $message)';
}

/// Message used when the API can't be reached at all (translated in apiErrors).
const String kNetworkErrorMessage =
    'Cannot reach the server. Check your connection.';

const ApiError networkError = ApiError(0, kNetworkErrorMessage);
