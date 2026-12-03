import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../domain/tracker_location_provider.dart';

/// Implementación real con `geolocator` (precisión baja, ubicación
/// aproximada). Android declara solo `ACCESS_COARSE_LOCATION`.
class GeolocatorTrackerLocationProvider implements TrackerLocationProvider {
  /// Tiempo máximo para obtener una posición antes de ofrecer la zona manual.
  static const timeLimit = Duration(seconds: 8);

  @override
  Future<TrackerLocationAccess> checkAccess() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return TrackerLocationAccess.serviceDisabled;
      }
      return switch (await Geolocator.checkPermission()) {
        LocationPermission.always ||
        LocationPermission.whileInUse => TrackerLocationAccess.granted,
        LocationPermission.deniedForever =>
          TrackerLocationAccess.permanentlyDenied,
        LocationPermission.denied || LocationPermission.unableToDetermine =>
          TrackerLocationAccess.needsPrompt,
      };
    } catch (_) {
      return TrackerLocationAccess.needsPrompt;
    }
  }

  @override
  Future<TrackerLocationResult> getApproximateLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const TrackerLocationResult.failed(
          TrackerLocationIssue.serviceDisabled,
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine) {
        permission = await Geolocator.requestPermission();
      }
      switch (permission) {
        case LocationPermission.deniedForever:
          return const TrackerLocationResult.failed(
            TrackerLocationIssue.permanentlyDenied,
          );
        case LocationPermission.denied:
        case LocationPermission.unableToDetermine:
          return const TrackerLocationResult.failed(
            TrackerLocationIssue.denied,
          );
        case LocationPermission.always:
        case LocationPermission.whileInUse:
          break;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: timeLimit,
          ),
        );
      } on TimeoutException {
        // Sin señal a tiempo (interiores, emulador): la última posición
        // conocida del sistema basta para ubicar la zona del gimnasio.
        position = await Geolocator.getLastKnownPosition();
      }
      if (position == null) {
        return const TrackerLocationResult.failed(
          TrackerLocationIssue.unavailable,
        );
      }
      return TrackerLocationResult.found(
        TrackerGpsFix(
          latitude: position.latitude,
          longitude: position.longitude,
        ),
      );
    } on LocationServiceDisabledException {
      return const TrackerLocationResult.failed(
        TrackerLocationIssue.serviceDisabled,
      );
    } on PermissionDeniedException {
      return const TrackerLocationResult.failed(TrackerLocationIssue.denied);
    } catch (_) {
      return const TrackerLocationResult.failed(
        TrackerLocationIssue.unavailable,
      );
    }
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
