// api_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../auth.dart';

/// Custom exception with a user-friendly message for all API failures.
class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}

/// Production-ready service for talking to the Smart Tourism backend.
class ApiService {
  ApiService._();

  /// Single source of truth for the backend base URL.
  /// For local work: flutter run --dart-define=API_URL=http://localhost:8000
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://smart-tourism-backend-p81r.onrender.com',
  );

  /// Long enough for a sleeping free-tier server to wake up.
  static const Duration _timeoutDuration = Duration(seconds: 60);

  /// Fetches tourism data (weather, crowd, AI recommendation) for [destination].
  ///
  /// Throws [ApiException] with a readable message on any failure:
  /// network issues, timeouts, non-200 responses, or malformed JSON.
  static Future<Map<String, dynamic>> getTourism(String destination) async {
    final trimmed = destination.trim();
    if (trimmed.isEmpty) {
      throw ApiException('Please enter a destination name.');
    }

    final decoded = await _get(
      Uri.parse('$baseUrl/tourism').replace(
        queryParameters: {'destination': trimmed},
      ),
      notFound: '"$trimmed" is not covered yet.',
    );
    if (decoded is Map<String, dynamic>) return decoded;
    throw ApiException('Unexpected response format from server.');
  }

  /// Fetches the weather and every place in [region] as they are right now.
  static Future<Map<String, dynamic>> getNow(String region) async {
    final decoded = await _get(
      Uri.parse('$baseUrl/now').replace(queryParameters: {'region': region}),
    );
    if (decoded is Map<String, dynamic>) return decoded;
    throw ApiException('Unexpected response format from server.');
  }

  /// Finds out what a search that matched no place may have meant.
  static Future<Map<String, dynamic>> lookup(String region, String query) async {
    final decoded = await _get(
      Uri.parse('$baseUrl/lookup').replace(
        queryParameters: {'region': region, 'q': query},
      ),
    );
    if (decoded is Map<String, dynamic>) return decoded;
    throw ApiException('Unexpected response format from server.');
  }

  // ---- For signed-in users ----

  static Future<Map<String, String>> _signedIn() async {
    final token = await Auth.backend?.token();
    if (token == null) throw ApiException('Please sign in again.');
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  static Future<List<Map<String, dynamic>>> getTrips() async {
    final headers = await _signedIn();
    final decoded = await _send(
      () => http.get(Uri.parse('$baseUrl/me/trips'), headers: headers),
    );
    return (decoded as List).cast<Map<String, dynamic>>();
  }

  static Future<void> saveTrip(String title, Map<String, dynamic> plan) async {
    final headers = await _signedIn();
    await _send(
      () => http.post(
        Uri.parse('$baseUrl/me/trips'),
        headers: headers,
        body: jsonEncode({'title': title, 'plan': plan}),
      ),
    );
  }

  static Future<void> deleteTrip(int id) async {
    final headers = await _signedIn();
    await _send(
      () => http.delete(Uri.parse('$baseUrl/me/trips/$id'), headers: headers),
    );
  }

  static Future<List<String>> getFavourites() async {
    final headers = await _signedIn();
    final decoded = await _send(
      () => http.get(Uri.parse('$baseUrl/me/favourites'), headers: headers),
    );
    return (decoded as List).cast<String>();
  }

  static Future<void> setFavourite(String slug, bool on) async {
    final headers = await _signedIn();
    final uri = Uri.parse('$baseUrl/me/favourites/$slug');
    await _send(
      () => on
          ? http.put(uri, headers: headers)
          : http.delete(uri, headers: headers),
    );
  }

  /// Fetches a timed plan for the chosen [places], given as slugs.
  static Future<Map<String, dynamic>> getPlan({
    required String region,
    required DateTime startDate,
    required int days,
    required List<String> places,
    required String dayStart,
    required String dayEnd,
    double? startLat,
    double? startLon,
  }) async {
    final decoded = await _get(
      Uri.parse('$baseUrl/plan').replace(
        queryParameters: {
          'region': region,
          'start_date': startDate.toIso8601String().substring(0, 10),
          'days': '$days',
          'place': places,
          'day_start': dayStart,
          'day_end': dayEnd,
          if (startLat != null) 'start_lat': '$startLat',
          if (startLon != null) 'start_lon': '$startLon',
        },
      ),
    );
    if (decoded is Map<String, dynamic>) return decoded;
    throw ApiException('Unexpected response format from server.');
  }

  /// Finds hotels, roads and landmarks near a [region], given as a slug.
  static Future<List<Map<String, dynamic>>> search(
    String region,
    String query,
  ) async {
    final decoded = await _get(
      Uri.parse('$baseUrl/search').replace(
        queryParameters: {'region': region, 'q': query},
      ),
    );
    if (decoded is List) return decoded.cast<Map<String, dynamic>>();
    throw ApiException('Unexpected response format from server.');
  }

  /// Sends how long a visitor waited. Returns the updated `crowd`
  /// estimate and `alternatives`.
  static Future<Map<String, dynamic>> reportWait({
    required String place,
    required int waitMinutes,
    required int hoursAgo,
  }) async {
    final decoded = await _send(
      () => http.post(
        Uri.parse('$baseUrl/reports'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'place': place,
          'wait_minutes': waitMinutes,
          'hours_ago': hoursAgo,
        }),
      ),
    );
    if (decoded is Map<String, dynamic> && decoded['crowd'] is Map) {
      return decoded;
    }
    throw ApiException('Unexpected response format from server.');
  }

  /// Sends how hard it was to park: "easy", "hard" or "full".
  /// Returns the updated `parking`.
  static Future<Map<String, dynamic>> reportParking({
    required String place,
    required String answer,
    required int hoursAgo,
  }) async {
    final decoded = await _send(
      () => http.post(
        Uri.parse('$baseUrl/parking-reports'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'place': place,
          'answer': answer,
          'hours_ago': hoursAgo,
        }),
      ),
    );
    if (decoded is Map<String, dynamic> && decoded['parking'] is Map) {
      return decoded;
    }
    throw ApiException('Unexpected response format from server.');
  }

  static Future<dynamic> _get(
    Uri uri, {
    String notFound = 'Not found on the server.',
  }) =>
      _send(() => http.get(uri), notFound: notFound);

  static Future<dynamic> _send(
    Future<http.Response> Function() request, {
    String notFound = 'Not found on the server.',
  }) async {
    http.Response response;
    try {
      response = await request().timeout(_timeoutDuration);
    } on TimeoutException {
      throw ApiException(
        'The request timed out. Please check your connection and try again.',
      );
    } on http.ClientException {
      throw ApiException(
        'Could not reach the server. Please check your connection and try again.',
      );
    } catch (e) {
      throw ApiException(
        'Could not reach the server. Please check your connection and try again.',
      );
    }

    switch (response.statusCode) {
      case 200 || 201:
        try {
          return jsonDecode(utf8.decode(response.bodyBytes));
        } on FormatException {
          throw ApiException('Failed to parse the server response.');
        }
      case 204:
        return null;
      case 401:
        throw ApiException('Please sign in again.');
      case 409:
        throw ApiException('You have too many saved trips. Delete one first.');
      case 404:
        throw ApiException(notFound);
      case 429:
        throw ApiException(
          'This place was reported just now. Please try again later.',
        );
      default:
        if (response.statusCode >= 500) {
          throw ApiException(
            'Server error (${response.statusCode}). Please try again later.',
          );
        }
        throw ApiException(
          'Request failed with status code ${response.statusCode}.',
        );
    }
  }
}