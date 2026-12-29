// api_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Custom exception with a user-friendly message for all API failures.
class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}

/// Production-ready service for talking to the Smart Tourism AI backend.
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

  /// Fetches every place the backend covers.
  static Future<List<Map<String, dynamic>>> getPlaces() async {
    final decoded = await _get(Uri.parse('$baseUrl/places'));
    if (decoded is List) return decoded.cast<Map<String, dynamic>>();
    throw ApiException('Unexpected response format from server.');
  }

  /// Fetches a timed plan for the chosen [places], given as slugs.
  static Future<Map<String, dynamic>> getPlan({
    required String region,
    required DateTime startDate,
    required int days,
    required List<String> places,
  }) async {
    final decoded = await _get(
      Uri.parse('$baseUrl/plan').replace(
        queryParameters: {
          'region': region,
          'start_date': startDate.toIso8601String().substring(0, 10),
          'days': '$days',
          'place': places,
        },
      ),
    );
    if (decoded is Map<String, dynamic>) return decoded;
    throw ApiException('Unexpected response format from server.');
  }

  /// Sends how long a visitor waited. Returns the updated crowd estimate.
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
    if (decoded case {'crowd': final Map<String, dynamic> crowd}) return crowd;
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
    } on http.ClientException catch (e) {
      throw ApiException('Network error: ${e.message}');
    } catch (e) {
      throw ApiException(
        'Unable to reach the server. Make sure the backend is running at $baseUrl.',
      );
    }

    switch (response.statusCode) {
      case 200 || 201:
        try {
          return jsonDecode(utf8.decode(response.bodyBytes));
        } on FormatException {
          throw ApiException('Failed to parse the server response.');
        }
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