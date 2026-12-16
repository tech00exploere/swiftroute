import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class LocationService {
  StreamSubscription<Position>? _locationSub;

  Future<bool> ensurePermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return false;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (e) {
      debugPrint('Location permission check failed: $e');
      return false;
    }
  }

  Future<LatLng?> getCurrentLocation() async {
    try {
      final hasPerm = await ensurePermission();
      if (!hasPerm) return null;

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      return LatLng(pos.latitude, pos.longitude);
    } catch (e) {
      debugPrint('Failed to get current GPS location: $e');
      return null;
    }
  }

  void startLiveTracking({
    required String orderId,
    required void Function(LatLng pos, double heading) onUpdate,
  }) async {
    _locationSub?.cancel();
    final hasPerm = await ensurePermission();
    if (!hasPerm) {
      debugPrint('GPS tracking not started: location permission denied');
      return;
    }

    final LocationSettings settings = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 5,
            intervalDuration: const Duration(seconds: 3),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 5,
          );

    _locationSub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (pos) => onUpdate(LatLng(pos.latitude, pos.longitude), pos.heading),
      onError: (e) => debugPrint('GPS stream error: $e'),
    );
  }

  void stopTracking() {
    _locationSub?.cancel();
    _locationSub = null;
  }
}
