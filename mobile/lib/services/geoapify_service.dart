import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';

class GeoapifyPlace {
  final String placeId;
  final String title;       // properties.address_line1
  final String subtitle;    // properties.address_line2
  final String formatted;   // properties.formatted
  final LatLng coordinates; // geometry.coordinates [lon, lat]
  final double confidence;  // properties.rank.confidence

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
    final coords = (geom['coordinates'] as List<dynamic>?) ?? [77.5946, 12.9716];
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
    double biasLat = 12.9716,
    double biasLon = 77.5946,
    String? apiKey,
  }) async {
    if (query.trim().length < 3) return [];

    if (apiKey != null && apiKey.isNotEmpty) {
      try {
        final response = await _dio.get(
          'https://api.geoapify.com/v1/geocode/autocomplete',
          queryParameters: {
            'text': query,
            'bias': 'proximity:$biasLon,$biasLat',
            'limit': 5,
            'apiKey': apiKey,
          },
          options: Options(
            receiveTimeout: const Duration(seconds: 4),
            validateStatus: (status) => status != null && status < 500,
          ),
        );

        if (response.statusCode == 200 && response.data != null) {
          final data = response.data as Map<String, dynamic>;
          final features = (data['features'] as List<dynamic>?) ?? [];
          return features
              .map((f) => GeoapifyPlace.fromFeature(f as Map<String, dynamic>))
              .toList();
        }
      } catch (_) {}
    }

    // Fallback to Photon OpenStreetMap Autocomplete
    try {
      final response = await _dio.get(
        'https://photon.komoot.io/api/',
        queryParameters: {
          'q': query,
          'lat': biasLat,
          'lon': biasLon,
          'limit': 5,
        },
        options: Options(
          receiveTimeout: const Duration(seconds: 4),
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        final features = (data['features'] as List<dynamic>?) ?? [];
        return features.map((f) {
          final props = (f['properties'] as Map<String, dynamic>?) ?? {};
          final geom = (f['geometry'] as Map<String, dynamic>?) ?? {};
          final coords = (geom['coordinates'] as List<dynamic>?) ?? [biasLon, biasLat];

          final name = (props['name'] as String?) ?? query;
          final street = (props['street'] as String?) ?? '';
          final city = (props['city'] as String?) ?? (props['state'] as String?) ?? 'Bengaluru';
          final country = (props['country'] as String?) ?? 'India';

          List<String> subParts = [];
          if (street.isNotEmpty && street != name) subParts.add(street);
          if (city.isNotEmpty) subParts.add(city);
          if (country.isNotEmpty) subParts.add(country);

          final subtitle = subParts.join(', ');
          final formatted = subtitle.isNotEmpty ? '$name, $subtitle' : name;

          return GeoapifyPlace(
            placeId: 'photon_${coords[0]}_${coords[1]}',
            title: name,
            subtitle: subtitle,
            formatted: formatted,
            coordinates: LatLng(
              (coords[1] as num).toDouble(),
              (coords[0] as num).toDouble(),
            ),
            confidence: 0.95,
          );
        }).toList();
      }
    } catch (_) {}

    return [];
  }
}
