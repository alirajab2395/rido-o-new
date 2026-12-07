import 'dart:convert';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Location + routing on the FREE OpenStreetMap stack — no API key,
/// no billing, no card. Real GPS plus:
///   - Routing: OSRM demo server (driving profile, GeoJSON geometry).
///   - Place search + reverse geocode: Nominatim (1 request/sec max).
/// No fake positions, no drawn maps, no invented distances.
class LocationService {
  static const String _nominatimUserAgent = 'Rido-O/1.0';

  /// Nominatim's usage policy: at most 1 request per second.
  static DateTime? _lastNominatimAt;

  static Future<void> _throttleNominatim() async {
    final last = _lastNominatimAt;
    if (last != null) {
      final wait =
          const Duration(seconds: 1) - DateTime.now().difference(last);
      if (wait > Duration.zero) await Future.delayed(wait);
    }
    _lastNominatimAt = DateTime.now();
  }

  static Future<Position> currentPosition() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError(
        'Location permission is required to book a ride.',
      );
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
  }

  static Stream<Position> positionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    );
  }

  /// Driving route from OSRM (OpenStreetMap routing).
  /// Returns road distance, ETA and the route polyline.
  /// OSRM geometry is GeoJSON: coordinates are [lng, lat] pairs.
  static Future<RouteInfo> route({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}'
      '?overview=full&geometries=geojson',
    );
    final res = await http.get(uri);
    if (res.statusCode != 200) {
      throw StateError('Route request failed (${res.statusCode}).');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['code'] != 'Ok') {
      throw StateError('Route error: ${json['code']}.');
    }
    final routes = json['routes'] as List;
    if (routes.isEmpty) {
      throw StateError('No route found.');
    }
    final route = routes.first as Map<String, dynamic>;
    final distanceM = (route['distance'] as num).toDouble();
    final durationS = (route['duration'] as num).toDouble();
    final coords =
        (route['geometry']['coordinates'] as List).cast<List<dynamic>>();
    return RouteInfo(
      distanceKm: distanceM / 1000,
      etaMinutes: (durationS / 60).ceil(),
      polyline: coords
          .map((c) => LatLng(
                (c[1] as num).toDouble(),
                (c[0] as num).toDouble(),
              ))
          .toList(),
    );
  }

  /// Forward geocoding (address search) via Nominatim.
  /// The query is scoped to Chakwal, Pakistan.
  static Future<List<PlaceResult>> searchPlaces(String query) async {
    await _throttleNominatim();
    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/search',
      {
        'format': 'json',
        'limit': '5',
        'q': '$query, Chakwal, Pakistan',
      },
    );
    final res = await http.get(
      uri,
      headers: {'User-Agent': _nominatimUserAgent},
    );
    if (res.statusCode != 200) {
      throw StateError('Place search failed (${res.statusCode}).');
    }
    final results = jsonDecode(res.body) as List;
    return results.map((r) {
      final item = r as Map<String, dynamic>;
      return PlaceResult(
        address: item['display_name'] as String,
        lat: double.parse(item['lat'] as String),
        lng: double.parse(item['lon'] as String),
      );
    }).toList();
  }

  /// Reverse geocoding via Nominatim: human-readable address for a
  /// GPS point (used for the pickup label).
  static Future<PlaceResult> reverseGeocode(LatLng point) async {
    await _throttleNominatim();
    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/reverse',
      {
        'format': 'json',
        'lat': point.latitude.toString(),
        'lon': point.longitude.toString(),
        'zoom': '18',
      },
    );
    final res = await http.get(
      uri,
      headers: {'User-Agent': _nominatimUserAgent},
    );
    if (res.statusCode != 200) {
      throw StateError('Reverse geocode failed (${res.statusCode}).');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    return PlaceResult(
      address: json['display_name'] as String? ?? 'My location',
      lat: point.latitude,
      lng: point.longitude,
    );
  }

  /// Standard base32 geohash (precision 7, ~150 m cells) for
  /// nearby-driver queries.
  static String geohash(double lat, double lng) {
    const base32 = '0123456789bcdefghjkmnpqrstuvwxyz';
    double latMin = -90, latMax = 90, lngMin = -180, lngMax = 180;
    final out = StringBuffer();
    var bit = 0;
    var ch = 0;
    var even = true;
    while (out.length < 7) {
      double mid;
      if (even) {
        mid = (lngMin + lngMax) / 2;
        if (lng >= mid) {
          ch = ch * 2 + 1;
          lngMin = mid;
        } else {
          ch = ch * 2;
          lngMax = mid;
        }
      } else {
        mid = (latMin + latMax) / 2;
        if (lat >= mid) {
          ch = ch * 2 + 1;
          latMin = mid;
        } else {
          ch = ch * 2;
          latMax = mid;
        }
      }
      even = !even;
      bit++;
      if (bit == 5) {
        out.write(base32[ch]);
        bit = 0;
        ch = 0;
      }
    }
    return out.toString();
  }
}

class RouteInfo {
  final double distanceKm;
  final int etaMinutes;
  final List<LatLng> polyline;

  const RouteInfo({
    required this.distanceKm,
    required this.etaMinutes,
    required this.polyline,
  });
}

class PlaceResult {
  final String address;
  final double lat;
  final double lng;

  const PlaceResult({
    required this.address,
    required this.lat,
    required this.lng,
  });

  LatLng get latLng => LatLng(lat, lng);
}

/// Straight-line distance in km (used only for radius filtering;
/// fares always use the road distance from [LocationService.route]).
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371;
  final dLat = (lat2 - lat1) * pi / 180;
  final dLng = (lng2 - lng1) * pi / 180;
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1 * pi / 180) *
          cos(lat2 * pi / 180) *
          sin(dLng / 2) *
          sin(dLng / 2);
  return 2 * r * asin(sqrt(a));
}
