import 'dart:convert';

import 'package:http/http.dart' as http;

class MapLocationResult {
  final String displayName;
  final double latitude;
  final double longitude;

  const MapLocationResult({
    required this.displayName,
    required this.latitude,
    required this.longitude,
  });
}

class MapLocationServiceException implements Exception {
  final String message;

  const MapLocationServiceException(this.message);

  @override
  String toString() => message;
}

class MapLocationService {
  final http.Client _client;
  final Uri _baseUri;
  final String _userAgent;

  MapLocationService({
    http.Client? client,
    Uri? baseUri,
    this._userAgent = 'Varian/1.0 (OpenStreetMap geocoding)',
  }) : _client = client ?? http.Client(),
       _baseUri = baseUri ?? Uri.parse('https://nominatim.openstreetmap.org');

  static String tileUrlForStyle(String style) => switch (style) {
    'satellite' =>
      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
    'terrain' => 'https://tile.opentopomap.org/{z}/{x}/{y}.png',
    _ => 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  };

  /// Parses direct `lat, lng` coordinates or a Google Maps URL (`@lat,lng`,
  /// `?q=lat,lng`, `?ll=lat,lng`, or `/maps/place/<Name>/@lat,lng`).
  static MapLocationResult? parseGoogleMapsInput(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final rawPair = RegExp(
      r'^(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)$',
    ).firstMatch(trimmed);
    if (rawPair != null) {
      final lat = double.tryParse(rawPair.group(1)!);
      final lng = double.tryParse(rawPair.group(2)!);
      if (lat != null &&
          lng != null &&
          lat >= -90 &&
          lat <= 90 &&
          lng >= -180 &&
          lng <= 180) {
        return MapLocationResult(
          displayName: '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
          latitude: lat,
          longitude: lng,
        );
      }
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;

    String? placeTitle;
    final placeIdx = uri.pathSegments.indexOf('place');
    if (placeIdx != -1 && placeIdx + 1 < uri.pathSegments.length) {
      final rawName = uri.pathSegments[placeIdx + 1];
      if (!rawName.startsWith('@')) {
        placeTitle = Uri.decodeComponent(rawName.replaceAll('+', ' ')).trim();
      }
    }

    final atMatch = RegExp(
      r'@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)',
    ).firstMatch(trimmed);
    if (atMatch != null) {
      final lat = double.tryParse(atMatch.group(1)!);
      final lng = double.tryParse(atMatch.group(2)!);
      if (lat != null &&
          lng != null &&
          lat >= -90 &&
          lat <= 90 &&
          lng >= -180 &&
          lng <= 180) {
        return MapLocationResult(
          displayName: placeTitle?.isNotEmpty == true
              ? placeTitle!
              : '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
          latitude: lat,
          longitude: lng,
        );
      }
    }

    for (final key in const ['q', 'll', 'query']) {
      final param = uri.queryParameters[key];
      if (param == null) continue;
      final pairMatch = RegExp(
        r'(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)',
      ).firstMatch(param);
      if (pairMatch != null) {
        final lat = double.tryParse(pairMatch.group(1)!);
        final lng = double.tryParse(pairMatch.group(2)!);
        if (lat != null &&
            lng != null &&
            lat >= -90 &&
            lat <= 90 &&
            lng >= -180 &&
            lng <= 180) {
          return MapLocationResult(
            displayName: placeTitle?.isNotEmpty == true
                ? placeTitle!
                : '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
            latitude: lat,
            longitude: lng,
          );
        }
      }
    }

    return null;
  }

  Future<List<MapLocationResult>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final parsedDirect = parseGoogleMapsInput(trimmed);
    if (parsedDirect != null) {
      return [parsedDirect];
    }
    var effectiveQuery = trimmed;
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme) {
      final qParam = uri.queryParameters['q'] ?? uri.queryParameters['query'];
      if (qParam != null && qParam.trim().isNotEmpty) {
        effectiveQuery = qParam.trim();
      } else {
        final placeIdx = uri.pathSegments.indexOf('place');
        if (placeIdx != -1 && placeIdx + 1 < uri.pathSegments.length) {
          effectiveQuery = Uri.decodeComponent(
            uri.pathSegments[placeIdx + 1].replaceAll('+', ' '),
          ).trim();
        }
      }
    }
    final response = await _request('/search', {
      'q': effectiveQuery,
      'format': 'jsonv2',
      'limit': '8',
      'addressdetails': '1',
    });
    final decoded = _decodeList(response);
    return decoded.map(_parseResult).whereType<MapLocationResult>().toList();
  }

  Future<MapLocationResult?> reverse(double latitude, double longitude) async {
    final response = await _request('/reverse', {
      'lat': latitude.toString(),
      'lon': longitude.toString(),
      'format': 'jsonv2',
      'zoom': '18',
      'addressdetails': '1',
    });
    if (response.trim().isEmpty) return null;
    final decoded = jsonDecode(response);
    if (decoded is! Map<String, dynamic>) return null;
    return _parseResult(decoded);
  }

  Future<String> _request(String path, Map<String, String> parameters) async {
    try {
      final uri = _baseUri.replace(
        path: '${_baseUri.path}$path',
        queryParameters: parameters,
      );
      final response = await _client
          .get(
            uri,
            headers: {'Accept': 'application/json', 'User-Agent': _userAgent},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const MapLocationServiceException('Geocoding request failed.');
      }
      return response.body;
    } on MapLocationServiceException {
      rethrow;
    } on FormatException {
      throw const MapLocationServiceException('Invalid geocoding response.');
    } catch (_) {
      throw const MapLocationServiceException(
        'Unable to reach geocoding service.',
      );
    }
  }

  List<dynamic> _decodeList(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! List<dynamic>) {
      throw const MapLocationServiceException('Invalid geocoding response.');
    }
    return decoded;
  }

  MapLocationResult? _parseResult(dynamic value) {
    if (value is! Map<String, dynamic>) return null;
    final latitude = double.tryParse('${value['lat']}');
    final longitude = double.tryParse('${value['lon']}');
    final displayName = value['display_name'];
    if (latitude == null ||
        longitude == null ||
        displayName is! String ||
        !latitude.isFinite ||
        !longitude.isFinite) {
      return null;
    }
    return MapLocationResult(
      displayName: displayName,
      latitude: latitude,
      longitude: longitude,
    );
  }
}
