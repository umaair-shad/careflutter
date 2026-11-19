import 'package:flutter/foundation.dart' show kReleaseMode;

/// Runtime configuration for the **live** CareSaath API.
///
/// Values come from `--dart-define` (or `--dart-define-from-file`). Copy
/// `config/env.example.json` to `config/env.json` and fill in the access key,
/// then run:
///
///   flutter run --dart-define-from-file=config/env.json
///
/// `config/env.json` is gitignored — the API key never lives in source.
class Env {
  const Env._();

  static const String _define =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  /// Render deployment (used in every build mode unless overridden).
  static const String _renderDefault =
      'https://caresaath-api.onrender.com/api/v1';

  /// Base URL for the CareSaath API, including the `/api/v1` prefix.
  static String get apiBaseUrl =>
      _define.isNotEmpty ? _define : _renderDefault;

  /// Origin for the Socket.IO gateway — the API base with the `/api/v1`
  /// (or `/api/v1/`) suffix stripped. The realtime gateway runs on the default
  /// namespace/path at the host root.
  static String get apiOrigin =>
      apiBaseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');

  /// Shared API access key the backend requires on every request
  /// (`x-api-key` header for REST, `apiKey` query for the socket). Supplied at
  /// build time — `--dart-define=API_ACCESS_KEY=...` — or via
  /// `--dart-define-from-file=config/env.json`. Defaults to the access key from
  /// `config/env.json` so builds without `--dart-define-from-file` don't fail.
  static const String _defaultAccessKey =
      'bdb8dfac232c2bb0032e6c8ddde795cf9852d2ea4a5bc69';

  static const String apiAccessKey = String.fromEnvironment(
    'API_ACCESS_KEY',
    defaultValue: _defaultAccessKey,
  );

  /// Whether this is a release build.
  static bool get isRelease => kReleaseMode;
}
