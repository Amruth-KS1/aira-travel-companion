import 'dart:convert';
import 'package:http/http.dart' as http;

class AviationstackException implements Exception {
  const AviationstackException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AviationstackFlight {
  AviationstackFlight({
    required this.flightNumber,
    required this.airline,
    required this.departureAirport,
    required this.arrivalAirport,
    required this.departureIata,
    required this.arrivalIata,
    required this.departureTime,
    required this.arrivalTime,
    required this.status,
  });

  final String flightNumber;
  final String airline;
  final String departureAirport;
  final String arrivalAirport;
  final String departureIata;
  final String arrivalIata;
  final DateTime departureTime;
  final DateTime arrivalTime;
  final String status;

  factory AviationstackFlight.fromJson(Map<String, dynamic> json) {
    final flightData = json['flight'] as Map<String, dynamic>? ?? {};
    final airlineData = json['airline'] as Map<String, dynamic>? ?? {};
    final depData = json['departure'] as Map<String, dynamic>? ?? {};
    final arrData = json['arrival'] as Map<String, dynamic>? ?? {};

    final flightNumber = flightData['iata']?.toString() ??
        flightData['number']?.toString() ??
        'Unknown';
    final airline = airlineData['name']?.toString() ?? 'Unknown Airline';
    
    final departureAirport = depData['airport']?.toString() ?? 'Unknown Airport';
    final departureIata = depData['iata']?.toString() ?? '';
    final departureTimeStr = depData['scheduled']?.toString();
    final departureTime = departureTimeStr != null
        ? DateTime.tryParse(departureTimeStr) ?? DateTime.now()
        : DateTime.now();

    final arrivalAirport = arrData['airport']?.toString() ?? 'Unknown Airport';
    final arrivalIata = arrData['iata']?.toString() ?? '';
    final arrivalTimeStr = arrData['scheduled']?.toString();
    final arrivalTime = arrivalTimeStr != null
        ? DateTime.tryParse(arrivalTimeStr) ?? departureTime.add(const Duration(hours: 2))
        : departureTime.add(const Duration(hours: 2));

    final status = json['flight_status']?.toString() ?? 'scheduled';

    return AviationstackFlight(
      flightNumber: flightNumber,
      airline: airline,
      departureAirport: departureAirport,
      arrivalAirport: arrivalAirport,
      departureIata: departureIata,
      arrivalIata: arrivalIata,
      departureTime: departureTime,
      arrivalTime: arrivalTime,
      status: status,
    );
  }
}

class AviationstackService {
  AviationstackService({
    http.Client? client,
    String? apiKey,
  })  : _client = client ?? http.Client(),
        _apiKey = apiKey ?? _defaultApiKey;

  static const String _defaultApiKey = 'ae011f11160bc0ef5b74a2049eaaf258';
  final http.Client _client;
  final String _apiKey;

  Future<List<AviationstackFlight>> searchFlights(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const [];
    }

    final queryParams = <String, String>{
      'access_key': _apiKey,
      'limit': '15',
    };

    // Smart query parameter selection:
    // If query matches 3 letters, search by departure airport IATA code
    // If it contains digits (like NH820), search by flight IATA code
    // Otherwise, search by flight IATA code (or general flights filtering)
    final isAirportCode = RegExp(r'^[A-Za-z]{3}$').hasMatch(trimmed);
    final hasDigits = RegExp(r'\d').hasMatch(trimmed);

    if (isAirportCode) {
      queryParams['dep_iata'] = trimmed.toUpperCase();
    } else if (hasDigits) {
      queryParams['flight_iata'] = trimmed.replaceAll(' ', '').toUpperCase();
    } else {
      // General search, try using flight_iata
      queryParams['flight_iata'] = trimmed.toUpperCase();
    }

    // Aviationstack Free API key does NOT support HTTPS, use http instead
    final uri = Uri.http(
      'api.aviationstack.com',
      '/v1/flights',
      queryParams,
    );

    try {
      final response = await _client.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AviationstackException(
          'Flight search failed (${response.statusCode}). Please check connection and try again.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const AviationstackException('Aviationstack returned an invalid response.');
      }

      if (decoded.containsKey('error')) {
        final errorMsg = decoded['error']['message'] ?? 'API error';
        throw AviationstackException('Aviationstack error: $errorMsg');
      }

      final dataList = decoded['data'];
      if (dataList is! List) {
        return const [];
      }

      return dataList
          .whereType<Map<String, dynamic>>()
          .map(AviationstackFlight.fromJson)
          .toList();
    } catch (e) {
      if (e is AviationstackException) {
        rethrow;
      }
      throw AviationstackException('Failed to load flights: $e');
    }
  }

  void dispose() {
    _client.close();
  }
}
