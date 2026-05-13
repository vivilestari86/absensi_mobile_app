import 'dart:async';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class AttendanceLocationService {
  const AttendanceLocationService._();

  static Future<Map<String, String>> getCurrentLocation() async {
    final position = await _currentPositionWithFallback(
      currentTimeout: const Duration(seconds: 3),
    );

    return _mapFromPosition(
      position,
      addressTimeout: const Duration(milliseconds: 900),
    );
  }

  static Future<Map<String, String>?> tryGetQuickLocation() async {
    try {
      final position = await _quickPosition();
      return _mapFromPosition(
        position,
        addressTimeout: Duration.zero,
        coordinateFallback: false,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<String?> resolveAddress({
    required double latitude,
    required double longitude,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    try {
      final placemarks = await placemarkFromCoordinates(
        latitude,
        longitude,
      ).timeout(timeout);

      if (placemarks.isEmpty) return null;
      return _formatPlacemark(placemarks.first);
    } catch (_) {
      return null;
    }
  }

  static Future<Position> _quickPosition() async {
    await _ensureLocationPermission();

    final cachedPosition = await Geolocator.getLastKnownPosition();
    if (cachedPosition != null) return cachedPosition;

    return Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.low,
      timeLimit: const Duration(milliseconds: 1500),
    ).timeout(const Duration(milliseconds: 1800));
  }

  static Future<Position> _currentPositionWithFallback({
    required Duration currentTimeout,
  }) async {
    await _ensureLocationPermission();

    try {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: currentTimeout,
      ).timeout(currentTimeout + const Duration(milliseconds: 300));
    } catch (_) {
      final cachedPosition = await Geolocator.getLastKnownPosition();
      if (cachedPosition != null) return cachedPosition;
      rethrow;
    }
  }

  static Future<void> _ensureLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw StateError('Location service is disabled');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError('Location permission is denied');
    }
  }

  static Future<Map<String, String>> _mapFromPosition(
    Position position, {
    required Duration addressTimeout,
    bool coordinateFallback = true,
  }) async {
    final coordinateAddress = _coordinateAddress(position);
    var address = coordinateFallback
        ? coordinateAddress
        : 'Loading street name...';

    if (addressTimeout.inMilliseconds > 0) {
      try {
        address =
            await resolveAddress(
              latitude: position.latitude,
              longitude: position.longitude,
              timeout: addressTimeout,
            ) ??
            coordinateAddress;
      } catch (_) {
        address = coordinateAddress;
      }
    }

    return {
      'lat': position.latitude.toString(),
      'lng': position.longitude.toString(),
      'address': address,
    };
  }

  static String? _formatPlacemark(Placemark place) {
    final parts = <String>[];

    for (final value in [
      place.street,
      place.subLocality,
      place.locality,
      place.administrativeArea,
    ]) {
      final text = value?.trim();
      if (text != null && text.isNotEmpty && !parts.contains(text)) {
        parts.add(text);
      }
    }

    if (parts.isEmpty) return null;
    return parts.join(', ');
  }

  static String _coordinateAddress(Position position) {
    return 'Lat ${position.latitude.toStringAsFixed(6)}, '
        'Lng ${position.longitude.toStringAsFixed(6)}';
  }
}
