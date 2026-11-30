/// Doner v1.0.9 — requester location for SOS / blood requests.
///
/// Uses the `geolocator` plugin (added in v1.0.9). Permission flow:
/// the plugin shows the OS dialog with the reason declared in
/// AndroidManifest (ACCESS_FINE_LOCATION + ACCESS_COARSE_LOCATION —
/// "blood request ke saath aap ki maujooda location bheji jati hai
/// taake donor mareez tak pahunch sake"). If the user denies, the
/// call returns null and the SOS form falls back to the manual
/// address/area fields — a request is NEVER stuck without location.
/// Every method never throws; failures surface as null.
library;

import 'package:geolocator/geolocator.dart';

import 'doner_v109.dart';

class LocationService {
  /// Current position, or null when permission is denied / location
  /// is off / the fix times out. Never throws, never blocks longer
  /// than ~15 seconds.
  static Future<RequestLocation?> currentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return RequestLocation(lat: pos.latitude, lng: pos.longitude);
    } catch (_) {
      return null;
    }
  }

  /// Opens the OS app-settings page so a user who tapped "never ask
  /// again" can re-enable location. Best-effort, never throws.
  static Future<void> openSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (_) {
      // Silent: the manual address fallback still works.
    }
  }
}
