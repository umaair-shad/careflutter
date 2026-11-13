import 'package:flutter/foundation.dart' show kReleaseMode;

/// Runtime configuration resolved from `--dart-define`, with sensible
/// build-mode defaults.
///
/// Dev (debug) points at the ngrok tunnel to the local NestJS backend; release
/// points at the Render deployment. Override either with
/// `--dart-define=API_BASE_URL=https://.../api/v1`.
class Env {
  const Env._();

  static const String _define =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  /// Local backend via ngrok (debug default).
  static const String _devDefault =
      'https://reoccupy-dodge-dexterity.ngrok-free.dev/api/v1';

  /// Render deployment (release default).
  static const String _prodDefault =
      'https://caresaath-api.onrender.com/api/v1';

  /// Base URL for the CareSaath API, including the `/api/v1` prefix.
  static String get apiBaseUrl =>
      _define.isNotEmpty ? _define : (kReleaseMode ? _prodDefault : _devDefault);

  /// Origin for the Socket.IO gateway — the API base with the `/api/v1`
  /// (or `/api/v1/`) suffix stripped. The realtime gateway runs on the default
  /// namespace/path at the host root.
  static String get apiOrigin =>
      apiBaseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');

  /// Shared API access key the backend requires on every request
  /// (`x-api-key` header for REST, `apiKey` query for the socket). Supplied at
  /// build time — `--dart-define=API_ACCESS_KEY=...` — so the secret stays out
  /// of source control. Empty when the backend doesn't enforce one.
  static const String apiAccessKey =
      String.fromEnvironment('API_ACCESS_KEY', defaultValue: '');

  /// Serve every API read from the in-app fixture layer instead of the network
  /// (`--dart-define=MOCK_DATA=true`), so the UI can be reviewed with realistic
  /// data. Defaults to false: a normal build always talks to the live API.
  ///
  /// Remove this constant, `core/network/mock_interceptor.dart` and the single
  /// `if (Env.mockData)` line in `dio_client.dart` to drop the layer entirely.
  static const bool mockData = bool.fromEnvironment('MOCK_DATA');

  /// Whether this is a release build.
  static bool get isRelease => kReleaseMode;
}
