import 'dart:convert';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

/// Location + routing. Real GPS and the real Google Directions API —
/// no fake positions, no drawn maps, no invented distances.
///
/// The Directions/Geocoding key is supplied at build time:
///   flutter build apk --dart-define=GOOGLE_MAPS_API_KEY=<key>
/// The Android Maps SDK key goes in AndroidManifest.xml instead.
/// If either key is missing, callers get a clear error and the UI
/// shows an honest "Maps key needed" state.
class LocationService {
  static const String mapsApiKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: '',
  );

  static bool get mapsKeyConfigured => mapsApiKey.isNotEmpty;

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

  /// Driving route from the Google Directions API.
  /// Returns road distance, ETA and the route polyline.
  static Future<RouteInfo> route({
    required LatLng origin,
    required LatLng destination,
  }) async {
    if (!mapsKeyConfigured) {
      throw StateError(
        'Google Maps API key is not configured. Add it with '
        '--dart-define=GOOGLE_MAPS_API_KEY=<key> and in '
        'AndroidManifest.xml (see BUILD_NOTES.md).',
      );
    }
    final uri = Uri.https('maps.googleapis.com', '/maps/api/directions/json', {
      'origin': '${origin.latitude},${origin.longitude}',
      'destination': '${destination.latitude},${destination.longitude}',
      'key': mapsApiKey,
    });
    final res = await http.get(uri);
    if (res.statusCode != 200) {
      throw StateError('Directions request failed (${res.statusCode}).');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] != 'OK') {
      throw StateError('Directions error: ${json['status']}.');
    }
    final routes = json['routes'] as List;
    final legs = routes.first['legs'] as List;
    final leg = legs.first as Map<String, dynamic>;
    final distanceM = (leg['distance']['value'] as num).toDouble();
    final durationS = (leg['duration']['value'] as num).toDouble();
    final points = routes.first['overview_polyline']['points'] as String;
    return RouteInfo(
      distanceKm: distanceM / 1000,
      etaMinutes: (durationS / 60).ceil(),
      polyline: decodePolyline(points),
    );
  }

  /// Forward geocoding (address search) via the Google Geocoding API.
  static Future<List<PlaceResult>> searchPlaces(String query) async {
    if (!mapsKeyConfigured) {
      throw StateError('Google Maps API key is not configured.');
    }
    final uri = Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
      'address': '$query, Chakwal, Pakistan',
      'key': mapsApiKey,
    });
    final res = await http.get(uri);
    if (res.statusCode != 200) {
      throw StateError('Place search failed (${res.statusCode}).');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final results = (json['results'] as List?) ?? [];
    return results.map((r) {
      final loc = r['geometry']['location'] as Map<String, dynamic>;
      return PlaceResult(
        address: r['formatted_address'] as String,
        lat: (loc['lat'] as num).toDouble(),
        lng: (loc['lng'] as num).toDouble(),
      );
    }).toList();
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

  /// Google encoded-polyline decoder.
  static List<LatLng> decodePolyline(String encoded) {
    final points = <LatLng>[];
    var index = 0;
    var lat = 0;
    var lng = 0;
    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int byte;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      final dlat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += dlat;
      shift = 0;
      result = 0;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      final dlng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += dlng;
      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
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
