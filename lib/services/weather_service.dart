import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperatureC,
    required this.rainChancePercent,
    required this.pm25,
    required this.conditionLabel,
    required this.weatherCode,
    required this.fetchedAt,
  });

  final double temperatureC;
  final int rainChancePercent;
  final double pm25;
  final String conditionLabel;
  final int weatherCode;
  final DateTime fetchedAt;

  IconData get icon {
    if (weatherCode == 0) return Icons.wb_sunny_rounded;
    if (weatherCode <= 3) return Icons.cloud_rounded;
    if (weatherCode <= 48) return Icons.foggy;
    if (weatherCode <= 67 || (weatherCode >= 80 && weatherCode <= 82)) {
      return Icons.umbrella_rounded;
    }
    if (weatherCode >= 95) return Icons.thunderstorm_rounded;
    return Icons.wb_cloudy_rounded;
  }

  Color get pm25Color {
    if (pm25 <= 25) return const Color(0xFF10B981);
    if (pm25 <= 50) return const Color(0xFFF59E0B);
    return const Color(0xFFEF4444);
  }
}

/// Fetches live temperature, rain probability, and PM2.5 air quality using
/// Open-Meteo's free public APIs (no API key required).
class OpenMeteoWeatherService {
  OpenMeteoWeatherService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  WeatherSnapshot? _cached;

  static final WeatherSnapshot fallbackSnapshot = WeatherSnapshot(
    temperatureC: 29,
    rainChancePercent: 10,
    pm25: 18,
    conditionLabel: 'ท้องฟ้าโปร่ง',
    weatherCode: 1,
    fetchedAt: DateTime.fromMillisecondsSinceEpoch(0),
  );

  /// Pure JSON parser (unit-testable) for Open-Meteo forecast + air-quality payloads.
  static WeatherSnapshot parsePayloads({
    required Map<String, dynamic> weatherJson,
    Map<String, dynamic>? airJson,
    DateTime? now,
  }) {
    final Map<String, dynamic> current =
        (weatherJson['current'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};
    final double temp =
        (current['temperature_2m'] as num?)?.toDouble() ?? 29.0;
    final int code = (current['weather_code'] as num?)?.toInt() ?? 1;
    final int rainProb =
        (current['precipitation_probability'] as num?)?.toInt() ?? 0;

    final Map<String, dynamic> airCurrent =
        (airJson?['current'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};
    final double pm25 = (airCurrent['pm2_5'] as num?)?.toDouble() ?? 18.0;

    return WeatherSnapshot(
      temperatureC: temp,
      rainChancePercent: rainProb.clamp(0, 100),
      pm25: pm25 < 0 ? 0 : pm25,
      conditionLabel: describeWmoCode(code),
      weatherCode: code,
      fetchedAt: now ?? DateTime.now(),
    );
  }

  static String describeWmoCode(int code) {
    if (code == 0) return 'ท้องฟ้าแจ่มใส';
    if (code == 1 || code == 2) return 'มีเมฆบางส่วน';
    if (code == 3) return 'มีเมฆมาก';
    if (code == 45 || code == 48) return 'มีหมอก';
    if (code >= 51 && code <= 67) return 'มีฝนตก';
    if (code >= 80 && code <= 82) return 'ฝนฟ้าคะนอง';
    if (code >= 95) return 'พายุฝนฟ้าคะนอง';
    return 'อากาศดี';
  }

  Future<WeatherSnapshot> fetchWeather({
    required double latitude,
    required double longitude,
    bool forceRefresh = false,
  }) async {
    final WeatherSnapshot? existing = _cached;
    if (!forceRefresh &&
        existing != null &&
        DateTime.now().difference(existing.fetchedAt) <
            const Duration(minutes: 15)) {
      return existing;
    }

    try {
      final Uri weatherUri = Uri.https(
        'api.open-meteo.com',
        '/v1/forecast',
        <String, String>{
          'latitude': latitude.toStringAsFixed(4),
          'longitude': longitude.toStringAsFixed(4),
          'current': 'temperature_2m,weather_code,precipitation_probability',
          'timezone': 'auto',
        },
      );
      final Uri airUri = Uri.https(
        'air-quality-api.open-meteo.com',
        '/v1/air-quality',
        <String, String>{
          'latitude': latitude.toStringAsFixed(4),
          'longitude': longitude.toStringAsFixed(4),
          'current': 'pm2_5',
        },
      );

      final List<http.Response> responses = await Future.wait<http.Response>(
        <Future<http.Response>>[
          _client.get(weatherUri).timeout(const Duration(seconds: 6)),
          _client.get(airUri).timeout(const Duration(seconds: 6)),
        ],
      );

      if (responses[0].statusCode == 200) {
        final Map<String, dynamic> weatherJson =
            jsonDecode(responses[0].body) as Map<String, dynamic>;
        Map<String, dynamic>? airJson;
        if (responses[1].statusCode == 200) {
          airJson = jsonDecode(responses[1].body) as Map<String, dynamic>;
        }
        final WeatherSnapshot parsed = parsePayloads(
          weatherJson: weatherJson,
          airJson: airJson,
        );
        _cached = parsed;
        return parsed;
      }
    } catch (_) {
      // Fall back gracefully if offline.
    }

    return _cached ?? fallbackSnapshot;
  }
}
