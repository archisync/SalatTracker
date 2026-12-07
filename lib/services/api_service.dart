// Free, key-less web APIs used by the app. All endpoints are hard-coded here.
//
//  * Prayer times ......... Aladhan  https://aladhan.com/prayer-times-api
//  * City search .......... Open-Meteo Geocoding https://open-meteo.com/en/docs/geocoding-api
//  * Time zone lookup ..... Open-Meteo Forecast (timezone=auto)
//  * Reverse geocoding .... BigDataCloud client API, Nominatim (OpenStreetMap) fallback
//  * IP geolocation ....... ipwho.is (fallback when GPS is unavailable, e.g. desktops)
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/prayer_engine.dart';
import '../data/models.dart';

class ApiEndpoints {
  static const aladhan = 'https://api.aladhan.com/v1';
  static const geocoding = 'https://geocoding-api.open-meteo.com/v1/search';
  static const forecast = 'https://api.open-meteo.com/v1/forecast';
  static const bigDataCloud = 'https://api.bigdatacloud.net/data/reverse-geocode-client';
  static const nominatim = 'https://nominatim.openstreetmap.org/reverse';
  static const ipWho = 'https://ipwho.is/';
}

class ApiService {
  ApiService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _timeout = Duration(seconds: 12);
  static const _headers = {'User-Agent': 'SalatTracker/1.0 (open-source prayer times app)', 'Accept': 'application/json'};

  Future<Object?> _getJson(Uri uri) async {
    final r = await _client.get(uri, headers: _headers).timeout(_timeout);
    if (r.statusCode != 200) throw HttpExceptionLite(r.statusCode, uri.host);
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  /// Fetches a whole Gregorian month of timings from Aladhan. Returned values
  /// are keyed by `yyyy-MM-dd` (the local civil date at the location).
  Future<Map<String, RawTimes>> aladhanMonth({
    required int year,
    required int month,
    required double lat,
    required double lng,
    required int method,
    required int school,
    required int latitudeAdjustment,
  }) async {
    final uri = Uri.parse('${ApiEndpoints.aladhan}/calendar/$year/$month').replace(queryParameters: {
      'latitude': lat.toStringAsFixed(5),
      'longitude': lng.toStringAsFixed(5),
      'method': '$method',
      'school': '$school',
      'latitudeAdjustmentMethod': '$latitudeAdjustment',
      // Standard midnight: halfway between sunset and sunrise.
      'midnightMode': '0',
      'iso8601': 'true',
      if (method == 15) 'shafaq': 'general',
    });
    final j = await _getJson(uri);
    if (j is! Map || j['code'] != 200 || j['data'] is! List) throw const FormatException('Unexpected Aladhan response');
    final out = <String, RawTimes>{};
    for (final day in j['data'] as List) {
      final t = day['timings'] as Map;
      DateTime p(String k) => DateTime.parse((t[k] as String).split(' ').first).toUtc();
      final g = (day['date']['gregorian']['date'] as String).split('-'); // DD-MM-YYYY
      final key = '${g[2]}-${g[1]}-${g[0]}';
      final dhuhr = p('Dhuhr');
      out[key] = RawTimes(
        imsak: p('Imsak'),
        fajr: p('Fajr'),
        sunrise: p('Sunrise'),
        solarNoon: dhuhr,
        dhuhr: dhuhr,
        asr: p('Asr'),
        sunset: p('Sunset'),
        maghrib: p('Maghrib'),
        isha: p('Isha'),
        midnight: p('Midnight'),
        firstThird: p('Firstthird'),
        lastThird: p('Lastthird'),
      );
    }
    return out;
  }

  /// City / place search.
  Future<List<LocationInfo>> searchPlaces(String query) async {
    if (query.trim().length < 2) return const [];
    final uri = Uri.parse(ApiEndpoints.geocoding).replace(queryParameters: {
      'name': query.trim(),
      'count': '15',
      'language': 'en',
      'format': 'json',
    });
    final j = await _getJson(uri);
    if (j is! Map || j['results'] is! List) return const [];
    return [
      for (final r in j['results'] as List)
        LocationInfo(
          name: [r['name'], r['admin1']].whereType<String>().toSet().join(', '),
          country: (r['country'] as String?) ?? '',
          countryCode: (r['country_code'] as String?) ?? '',
          latitude: (r['latitude'] as num).toDouble(),
          longitude: (r['longitude'] as num).toDouble(),
          timezone: (r['timezone'] as String?) ?? '',
          source: LocationSource.search,
        ),
    ];
  }

  /// IANA time zone for a coordinate.
  Future<String?> timezoneFor(double lat, double lng) async {
    final uri = Uri.parse(ApiEndpoints.forecast).replace(queryParameters: {
      'latitude': lat.toStringAsFixed(4),
      'longitude': lng.toStringAsFixed(4),
      'timezone': 'auto',
      'forecast_days': '1',
    });
    final j = await _getJson(uri);
    return j is Map ? j['timezone'] as String? : null;
  }

  /// Place name for a coordinate: (city, country, countryCode).
  Future<(String, String, String)?> reverseGeocode(double lat, double lng) async {
    try {
      final uri = Uri.parse(ApiEndpoints.bigDataCloud).replace(queryParameters: {
        'latitude': '$lat',
        'longitude': '$lng',
        'localityLanguage': 'en',
      });
      final j = await _getJson(uri);
      if (j is Map) {
        final city = [j['city'], j['locality'], j['principalSubdivision']]
            .whereType<String>()
            .firstWhere((s) => s.isNotEmpty, orElse: () => '');
        if (city.isNotEmpty) {
          return (city, (j['countryName'] as String?) ?? '', (j['countryCode'] as String?) ?? '');
        }
      }
    } catch (_) {}
    final uri = Uri.parse(ApiEndpoints.nominatim).replace(queryParameters: {
      'lat': '$lat',
      'lon': '$lng',
      'format': 'jsonv2',
      'zoom': '10',
      'accept-language': 'en',
    });
    final j = await _getJson(uri);
    if (j is! Map || j['address'] is! Map) return null;
    final a = j['address'] as Map;
    final city = [a['city'], a['town'], a['village'], a['county'], a['state']]
        .whereType<String>()
        .firstWhere((s) => s.isNotEmpty, orElse: () => 'My location');
    return (city, (a['country'] as String?) ?? '', ((a['country_code'] as String?) ?? '').toUpperCase());
  }

  /// Approximate location from the public IP address.
  Future<LocationInfo?> ipLocation() async {
    final j = await _getJson(Uri.parse(ApiEndpoints.ipWho));
    if (j is! Map || j['success'] != true) return null;
    return LocationInfo(
      name: (j['city'] as String?) ?? 'My location',
      country: (j['country'] as String?) ?? '',
      countryCode: (j['country_code'] as String?) ?? '',
      latitude: (j['latitude'] as num).toDouble(),
      longitude: (j['longitude'] as num).toDouble(),
      timezone: (j['timezone'] is Map ? j['timezone']['id'] as String? : null) ?? '',
      source: LocationSource.ip,
    );
  }
}

class HttpExceptionLite implements Exception {
  final int status;
  final String host;
  const HttpExceptionLite(this.status, this.host);
  @override
  String toString() => 'HTTP $status from $host';
}
