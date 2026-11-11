import 'dart:convert';

/// JWT helpers ported from `carenative/src/api/session.ts`. The payload is
/// decoded without verification (the API verifies).

String? _safeBase64Decode(String str) {
  var output = str.replaceAll('-', '+').replaceAll('_', '/');
  switch (output.length % 4) {
    case 0:
      break;
    case 2:
      output += '==';
      break;
    case 3:
      output += '=';
      break;
    default:
      return null;
  }
  try {
    return utf8.decode(base64.decode(output));
  } catch (_) {
    return null;
  }
}

/// Decodes the JWT payload (middle segment) without verifying the signature.
Map<String, dynamic>? decodeToken(String token) {
  try {
    final part = token.split('.').elementAtOrNull(1);
    if (part == null || part.isEmpty) return null;
    final decoded = _safeBase64Decode(part);
    if (decoded == null) return null;
    final json = jsonDecode(decoded);
    return json is Map<String, dynamic> ? json : null;
  } catch (_) {
    return null;
  }
}

/// Whether a JWT is expired, or will expire within [skewSeconds]. A null token
/// is treated as expired; a token without an `exp` claim is treated as valid.
bool isTokenExpired(String? token, {int skewSeconds = 30}) {
  if (token == null) return true;
  final payload = decodeToken(token);
  final exp = payload?['exp'];
  if (exp is! num) return false;
  return DateTime.now().millisecondsSinceEpoch >= (exp - skewSeconds) * 1000;
}
