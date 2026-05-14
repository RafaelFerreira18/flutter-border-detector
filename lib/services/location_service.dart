import 'package:geolocator/geolocator.dart';

class LocationInfo {
  final double latitude;
  final double longitude;
  final String displayString;

  const LocationInfo({
    required this.latitude,
    required this.longitude,
    required this.displayString,
  });
}

/// Obtém a localização atual do dispositivo.
/// Retorna null se a permissão for negada ou se ocorrer erro.
Future<LocationInfo?> getCurrentLocation() async {
  try {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return null;
    }
    if (permission == LocationPermission.deniedForever) return null;

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 10),
      ),
    );

    final lat = pos.latitude;
    final lon = pos.longitude;
    final latStr =
        '${lat.abs().toStringAsFixed(5)}° ${lat >= 0 ? 'N' : 'S'}';
    final lonStr =
        '${lon.abs().toStringAsFixed(5)}° ${lon >= 0 ? 'L' : 'O'}';

    return LocationInfo(
      latitude: lat,
      longitude: lon,
      displayString: '$latStr, $lonStr',
    );
  } catch (_) {
    return null;
  }
}
