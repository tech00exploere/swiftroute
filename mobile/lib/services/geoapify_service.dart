import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import '../core/network/dio_client.dart';

class GeoapifyPlace {
  final String placeId;
  final String title;       // address_line1 or name
  final String subtitle;    // address_line2 or city/state
  final String formatted;   // formatted address string
  final LatLng coordinates; // geometry.coordinates [lat, lon]
  final double confidence;

  GeoapifyPlace({
    required this.placeId,
    required this.title,
    required this.subtitle,
    required this.formatted,
    required this.coordinates,
    required this.confidence,
  });

  factory GeoapifyPlace.fromFeature(Map<String, dynamic> feature) {
    final props = (feature['properties'] as Map<String, dynamic>?) ?? {};
    final geom = (feature['geometry'] as Map<String, dynamic>?) ?? {};
    final coords = geom['coordinates'] as List<dynamic>?;
    if (coords == null || coords.length < 2) {
      throw const FormatException('Missing coordinates in geocoding feature');
    }
    final rank = props['rank'] as Map<String, dynamic>?;

    final formattedStr = props['formatted']?.toString() ?? '';
    final line1 = props['address_line1']?.toString() ?? props['name']?.toString() ?? formattedStr;
    final line2 = props['address_line2']?.toString() ?? props['street']?.toString() ?? props['city']?.toString() ?? '';

    return GeoapifyPlace(
      placeId: props['place_id']?.toString() ?? '',
      title: line1.isNotEmpty ? line1 : 'Selected Address',
      subtitle: line2,
      formatted: formattedStr.isNotEmpty ? formattedStr : line1,
      coordinates: LatLng(
        (coords[1] as num).toDouble(), // lat
        (coords[0] as num).toDouble(), // lon
      ),
      confidence: (rank?['confidence'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

class GeoapifyService {
  final Dio _dio = Dio();

  Future<List<GeoapifyPlace>> autocomplete({
    required String query,
    double? biasLat,
    double? biasLon,
    String? apiKey,
  }) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return [];

    // 1. Try Photon OpenStreetMap Autocomplete with custom Mobile User-Agent Header
    try {
      final queryParams = <String, dynamic>{
        'q': trimmed,
        'limit': 6,
      };
      if (biasLat != null && biasLon != null) {
        queryParams['lat'] = biasLat;
        queryParams['lon'] = biasLon;
      }

      final response = await _dio.get(
        'https://photon.komoot.io/api/',
        queryParameters: queryParams,
        options: Options(
          receiveTimeout: const Duration(seconds: 4),
          connectTimeout: const Duration(seconds: 4),
          headers: {
            'User-Agent': 'SwiftRouteApp/1.0 (com.swiftroute.app)',
            'Accept': 'application/json',
          },
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final features = (data['features'] as List<dynamic>?) ?? [];
        if (features.isNotEmpty) {
          final results = <GeoapifyPlace>[];
          for (final f in features) {
            final props = (f['properties'] as Map<String, dynamic>?) ?? {};
            final geom = (f['geometry'] as Map<String, dynamic>?) ?? {};
            final coords = geom['coordinates'] as List<dynamic>?;
            if (coords == null || coords.length < 2) continue;

            final name = (props['name'] as String?) ?? trimmed;
            final street = (props['street'] as String?) ?? '';
            final city = (props['city'] as String?) ?? (props['state'] as String?) ?? '';
            final country = (props['country'] as String?) ?? 'India';

            List<String> subParts = [];
            if (street.isNotEmpty && street != name) subParts.add(street);
            if (city.isNotEmpty) subParts.add(city);
            if (country.isNotEmpty) subParts.add(country);

            final subtitle = subParts.join(', ');
            final formatted = subtitle.isNotEmpty ? '$name, $subtitle' : name;

            results.add(GeoapifyPlace(
              placeId: 'photon_${coords[0]}_${coords[1]}',
              title: name,
              subtitle: subtitle,
              formatted: formatted,
              coordinates: LatLng(
                (coords[1] as num).toDouble(),
                (coords[0] as num).toDouble(),
              ),
              confidence: 0.95,
            ));
          }
          if (results.isNotEmpty) return results;
        }
      }
    } catch (e) {
      debugPrint('Photon geocoding error: $e');
    }

    // 2. Try OpenStreetMap Nominatim API Fallback (with compulsory User-Agent)
    try {
      final response = await _dio.get(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: {
          'q': '$trimmed, India',
          'format': 'json',
          'addressdetails': '1',
          'limit': 5,
        },
        options: Options(
          receiveTimeout: const Duration(seconds: 4),
          connectTimeout: const Duration(seconds: 4),
          headers: {
            'User-Agent': 'SwiftRouteApp/1.0 (com.swiftroute.app)',
            'Accept': 'application/json',
          },
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      if (response.statusCode == 200 && response.data is List) {
        final List list = response.data;
        if (list.isNotEmpty) {
          return list.map((item) {
            final displayName = (item['display_name'] as String?) ?? trimmed;
            final lat = double.parse(item['lat'].toString());
            final lon = double.parse(item['lon'].toString());
            final parts = displayName.split(',');
            final title = parts[0].trim();
            final subtitle = parts.length > 1 ? parts.sublist(1, min(parts.length, 3)).join(',').trim() : '';

            return GeoapifyPlace(
              placeId: 'nom_${item['place_id']}',
              title: title,
              subtitle: subtitle,
              formatted: displayName,
              coordinates: LatLng(lat, lon),
              confidence: 0.9,
            );
          }).toList();
        }
      }
    } catch (e) {
      debugPrint('Nominatim geocoding error: $e');
    }

    // 3. Backend Nominatim Address Parser Fallback (POST /api/v1/ai/parse-address)
    try {
      final backendDio = DioClient().dio;
      final response = await backendDio.post('/ai/parse-address', data: {'raw_address': trimmed});
      if (response.statusCode == 200 && response.data != null) {
        final coords = response.data['coordinates'] as List?;
        if (coords != null && coords.length >= 2) {
          final normalized = response.data['normalized_address'] as String? ?? trimmed;
          final lat = (coords[1] as num).toDouble();
          final lon = (coords[0] as num).toDouble();

          return [
            GeoapifyPlace(
              placeId: 'backend_nom_${DateTime.now().millisecondsSinceEpoch}',
              title: trimmed,
              subtitle: normalized,
              formatted: normalized,
              coordinates: LatLng(lat, lon),
              confidence: 0.9,
            ),
          ];
        }
      }
    } catch (_) {}

    return [];
  }

  int min(int a, int b) => a < b ? a : b;
}
