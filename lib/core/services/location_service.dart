import 'package:flutter/foundation.dart';
import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../domain/expense_location.dart';

/// Outcome of a foreground location-permission check.
enum LocationPermissionState {
  granted,
  denied,
  permanentlyDenied,
  serviceDisabled,
}

/// Cross-platform current-position + reverse-geocode helper.
///
/// Never throws to UI callers; failures log and return null.
class LocationService {
  const LocationService();

  /// Resolves either a textual address or a `latitude, longitude` pair.
  ///
  /// Coordinate parsing stays local so pasted GPS values also work on web,
  /// where the platform geocoding plugin is unavailable.
  Future<ExpenseLocation?> resolveQuery(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;

    final coordinates = parseGpsCoordinates(trimmed);
    if (coordinates != null) {
      return ExpenseLocation(
        latitude: coordinates.latitude,
        longitude: coordinates.longitude,
        address: await reverseGeocode(
          coordinates.latitude,
          coordinates.longitude,
        ),
        source: ExpenseLocationSource.manual,
      );
    }

    if (kIsWeb) return null;
    try {
      final locations = await locationFromAddress(trimmed);
      if (locations.isEmpty) return null;
      final location = locations.first;
      return ExpenseLocation(
        latitude: location.latitude,
        longitude: location.longitude,
        address:
            await reverseGeocode(location.latitude, location.longitude) ??
            trimmed,
        source: ExpenseLocationSource.manual,
      );
    } catch (e, st) {
      Log.warning('Forward geocode failed', error: e, stackTrace: st);
      return null;
    }
  }

  Future<LocationPermissionState> ensureWhenInUsePermission({
    bool request = true,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return LocationPermissionState.serviceDisabled;

      var status = await Permission.locationWhenInUse.status;
      if (!status.isGranted && !status.isLimited && request) {
        status = await Permission.locationWhenInUse.request();
      }
      if (status.isGranted || status.isLimited) {
        return LocationPermissionState.granted;
      }
      if (status.isPermanentlyDenied) {
        return LocationPermissionState.permanentlyDenied;
      }
      return LocationPermissionState.denied;
    } catch (e, st) {
      Log.warning('Location permission check failed', error: e, stackTrace: st);
      return LocationPermissionState.denied;
    }
  }

  Future<ExpenseLocation?> currentLocation({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final permission = await ensureWhenInUsePermission();
    if (permission != LocationPermissionState.granted) return null;

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: timeout,
        ),
      );
    } catch (e, st) {
      Log.warning(
        'getCurrentPosition failed, trying last known',
        error: e,
        stackTrace: st,
      );
      try {
        position = await Geolocator.getLastKnownPosition();
      } catch (e2, st2) {
        Log.warning('getLastKnownPosition failed', error: e2, stackTrace: st2);
      }
    }
    if (position == null) return null;

    final address = await reverseGeocode(position.latitude, position.longitude);
    return ExpenseLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      address: address,
      source: ExpenseLocationSource.device,
    );
  }

  Future<String?> reverseGeocode(double latitude, double longitude) async {
    if (kIsWeb) return null;
    try {
      final marks = await placemarkFromCoordinates(latitude, longitude);
      if (marks.isEmpty) return null;
      return formatPlacemarkAddress(marks.first);
    } catch (e, st) {
      Log.warning('reverseGeocode failed', error: e, stackTrace: st);
      return null;
    }
  }
}

/// Parses common pasted GPS formats such as `24.7136, 46.6753` and
/// `geo:24.7136,46.6753`.
({double latitude, double longitude})? parseGpsCoordinates(String input) {
  var value = input.trim();
  value = value.replaceFirst(
    RegExp(r'^(?:geo|gps|coordinates?)\s*:\s*', caseSensitive: false),
    '',
  );
  final match = RegExp(
    r'^([+-]?(?:\d+(?:\.\d+)?|\.\d+))\s*[,;\s]\s*'
    r'([+-]?(?:\d+(?:\.\d+)?|\.\d+))$',
  ).firstMatch(value);
  if (match == null) return null;

  final latitude = double.tryParse(match.group(1)!);
  final longitude = double.tryParse(match.group(2)!);
  if (latitude == null || longitude == null) return null;
  if (latitude < -90 || latitude > 90) return null;
  if (longitude < -180 || longitude > 180) return null;
  return (latitude: latitude, longitude: longitude);
}

/// Builds a one-line address from a [Placemark]-like set of fields.
String? formatPlacemarkAddress(
  Placemark mark, {
  String? street,
  String? subLocality,
  String? locality,
  String? administrativeArea,
  String? country,
}) {
  return joinAddressParts([
    street ?? mark.street,
    subLocality ?? mark.subLocality,
    locality ?? mark.locality,
    administrativeArea ?? mark.administrativeArea,
    country ?? mark.country,
  ]);
}

/// Joins non-empty address parts, dropping consecutive duplicates.
String? joinAddressParts(Iterable<String?> parts) {
  final values = <String>[];
  for (final part in parts) {
    final trimmed = part?.trim();
    if (trimmed == null || trimmed.isEmpty) continue;
    if (values.isNotEmpty && values.last == trimmed) continue;
    values.add(trimmed);
  }
  return values.isEmpty ? null : values.join(', ');
}

final locationServiceProvider = Provider<LocationService>((ref) {
  return const LocationService();
});
