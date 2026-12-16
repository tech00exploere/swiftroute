import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

class RouteResult {
  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;

  const RouteResult({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
  });
}

class RouteService {
  static const String _baseUrl = 'https://router.project-osrm.org/route/v1/driving';
  final Dio _dio = Dio();

  Future<RouteResult?> fetchRoadRoute({
    required LatLng origin,
    required LatLng destination,
  }) async {
    // OSRM expects "lng,lat;lng,lat"
    final url = '$_baseUrl/${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}'
        '?overview=full&geometries=geojson';

    try {
      final response = await _dio.get(url, options: Options(receiveTimeout: const Duration(seconds: 8)));
      if (response.statusCode != 200 || response.data == null) return null;

      final data = response.data as Map<String, dynamic>;
      if (data['code'] != 'Ok') return null;

      final routes = data['routes'] as List<dynamic>;
      if (routes.isEmpty) return null;

      final primaryRoute = routes.first as Map<String, dynamic>;
      final geometry = primaryRoute['geometry'] as Map<String, dynamic>;
      final rawCoords = geometry['coordinates'] as List<dynamic>;

      // Convert GeoJSON [lng, lat] pairs into LatLng(lat, lng)
      final points = rawCoords.map((coord) {
        final pair = coord as List<dynamic>;
        return LatLng(
          (pair[1] as num).toDouble(),
          (pair[0] as num).toDouble(),
        );
      }).toList();

      return RouteResult(
        points: points,
        distanceMeters: (primaryRoute['distance'] as num).toDouble(),
        durationSeconds: (primaryRoute['duration'] as num).toDouble(),
      );
    } catch (e) {
      debugPrint('Error fetching OSRM road geometry: $e');
      return null;
    }
  }
}
