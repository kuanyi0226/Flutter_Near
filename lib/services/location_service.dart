import 'package:geolocator/geolocator.dart';

/// Responsible for:
/// - Requesting location permissions
/// - Fetching the current high-accuracy location
class LocationService {
  /// Checks and requests location permission from the user.
  /// Returns [true] if permission is granted, otherwise [false].
  static Future<bool> ensurePermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      // Location services are disabled on the device
      return false;
    }

    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        // Permissions are denied by the user
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      // Permissions are denied forever, user needs to go to settings
      return false;
    }

    return true;
  }

  /// Gets the current high-accuracy position.
  /// Returns [Position] if successful, or [null] if permission is denied.
  static Future<Position?> getCurrentPosition() async {
    final hasPermission = await ensurePermission();
    if (!hasPermission) return null;

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return pos;
    } catch (_) {
      return null;
    }
  }
}
