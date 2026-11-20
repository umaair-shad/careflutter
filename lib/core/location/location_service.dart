import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// A plain latitude/longitude pair (kept independent of any map SDK).
class LatLng {
  const LatLng(this.lat, this.lng, [this.accuracy = 0]);
  final double lat;
  final double lng;

  /// Device-reported horizontal accuracy in metres. The backend widens its
  /// geofence by up to a capped amount so an uncertain fix near the doorstep
  /// still passes. Always the device's own figure, never an invented one.
  final double accuracy;
}

/// Outcome of trying to turn on the device's location service via Android's
/// native Play Services resolution dialog.
enum LocationEnableOutcome { enabled, dismissed, unavailable }

/// Why a location request could not complete — surfaced so the UI can show a
/// precise, actionable message instead of a generic failure.
enum LocationFailure { serviceOff, denied, deniedForever, error }

/// Thin wrapper over geolocator: permission handling + a single fix. Keeps the
/// permission dance (service enabled → check → request) in one place so every
/// caller behaves the same.
class LocationService {
  const LocationService();

  static const _channel = MethodChannel('com.caresaath/location');

  /// Triggers Android's native in-app "Turn on device location" dialog via
  /// Google Play Services SettingsClient. Returns [LocationEnableOutcome.unavailable]
  /// on iOS/web or devices without Play Services so callers can fall back to
  /// opening system location settings.
  Future<LocationEnableOutcome> requestEnableService() async {
    if (kIsWeb || !Platform.isAndroid) {
      return LocationEnableOutcome.unavailable;
    }
    try {
      final res = await _channel.invokeMethod<String>('requestLocationService');
      return switch (res) {
        'enabled' => LocationEnableOutcome.enabled,
        'dismissed' => LocationEnableOutcome.dismissed,
        _ => LocationEnableOutcome.unavailable,
      };
    } catch (_) {
      return LocationEnableOutcome.unavailable;
    }
  }

  /// Requests live-location access once, right after a successful login. This
  /// never takes a GPS fix and is never called from splash/welcome — the OS
  /// prompt therefore appears only after the user is actually signed in.
  Future<void> requestPermission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
    } catch (_) {/* permission prompts must never block login */}
  }

  /// Ensures location services are on and permission is granted, requesting it
  /// if needed. Returns null on success, or the reason it failed.
  Future<LocationFailure?> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationFailure.serviceOff;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever) {
      return LocationFailure.deniedForever;
    }
    if (perm == LocationPermission.denied) return LocationFailure.denied;
    return null;
  }

  /// Read-only check used by the signed-in location gate. Never prompts.
  /// Returns true on error so a plugin failure can never lock the app.
  Future<bool> isEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return true;
    }
  }

  /// A single high-accuracy fix, or null with the failure reason via [onError].
  Future<LatLng?> current({void Function(LocationFailure)? onError}) async {
    final fail = await ensurePermission();
    if (fail != null) {
      onError?.call(fail);
      return null;
    }
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      return LatLng(pos.latitude, pos.longitude, pos.accuracy);
    } catch (_) {
      onError?.call(LocationFailure.error);
      return null;
    }
  }
}

final locationServiceProvider =
    Provider<LocationService>((ref) => const LocationService());

extension LocationFailureMessage on LocationFailure {
  String get message => switch (this) {
        LocationFailure.serviceOff =>
          'Location is turned off. Enable it in your phone settings.',
        LocationFailure.denied =>
          'Location permission is needed to use your current spot.',
        LocationFailure.deniedForever =>
          'Location is blocked. Allow it for Care Saath in app settings.',
        LocationFailure.error => 'Could not get your location. Try again.',
      };
}
