import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/hotel_place.dart';

class GeoapifyException implements Exception {
  const GeoapifyException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GeoapifyService {
  GeoapifyService({
    http.Client? client,
    String? apiKey,
  })  : _client = client ?? http.Client(),
        _apiKey = apiKey ?? _defaultApiKey;

  static const String _defaultApiKey = String.fromEnvironment(
    'GEOAPIFY_API_KEY',
    defaultValue: '05e71547d11d4d3aa21ce97cad23c007',
  );

  final http.Client _client;
  final String _apiKey;

  Future<List<HotelPlace>> searchHotels(String query) async {
    final trimmedQuery = query.trim();
    if (trimmedQuery.length < 2) {
      return const [];
    }

    final uri = Uri.https(
      'api.geoapify.com',
      '/v1/geocode/autocomplete',
      {
        'text': trimmedQuery,
        'limit': '8',
        'format': 'geojson',
        'apiKey': _apiKey,
      },
    );

    final response = await _client.get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw GeoapifyException(
        'Hotel search failed (${response.statusCode}). Please try again.',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const GeoapifyException('Geoapify returned an invalid response.');
    }

    final features = decoded['features'];
    if (features is! List) {
      return const [];
    }

    return features
        .whereType<Map<String, dynamic>>()
        .map(HotelPlace.fromGeoapifyFeature)
        .toList(growable: false);
  }

  void dispose() {
    _client.close();
  }
}
