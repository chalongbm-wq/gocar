import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/ev_station.dart';

class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.maneuverType,
    required this.modifier,
    required this.distanceMeters,
  });

  final String instruction;
  final String maneuverType;
  final String modifier;
  final double distanceMeters;

  String get formattedDistance {
    if (distanceMeters >= 1000) {
      return '${(distanceMeters / 1000).toStringAsFixed(1)} กม.';
    }
    return '${distanceMeters.round()} ม.';
  }
}

class DrivingRoute {
  const DrivingRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.steps,
    required this.isEstimatedFallback,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<RouteStep> steps;
  final bool isEstimatedFallback;

  double get distanceKm => distanceMeters / 1000.0;
  int get durationMinutes => (durationSeconds / 60.0).ceil().clamp(1, 999);
}

/// Fetches turn-by-turn road driving routes with multi-server redundancy:
/// 1. FOSSGIS OpenStreetMap Car Router (`routing.openstreetmap.de`)
/// 2. OSRM Public Demo Router (`router.project-osrm.org`)
class OsrmRouteService {
  OsrmRouteService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<DrivingRoute> fetchDrivingRoute({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final String coords = '${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}';

    final List<Uri> endpoints = <Uri>[
      Uri.https(
        'routing.openstreetmap.de',
        '/routed-car/route/v1/driving/$coords',
        const <String, String>{
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'true',
        },
      ),
      Uri.https(
        'router.project-osrm.org',
        '/route/v1/driving/$coords',
        const <String, String>{
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'true',
        },
      ),
    ];

    for (final Uri uri in endpoints) {
      try {
        final http.Response response = await _client.get(
          uri,
          headers: const <String, String>{
            'User-Agent': 'GoCarApp/1.3 (com.gocar.app)',
            'Accept': 'application/json',
          },
        ).timeout(const Duration(seconds: 12));

        if (response.statusCode == 200) {
          final Map<String, dynamic> decoded =
              jsonDecode(response.body) as Map<String, dynamic>;
          final DrivingRoute? parsed = parseRouteJson(decoded);
          if (parsed != null) {
            return parsed;
          }
        }
      } catch (_) {
        // Try next routing server.
      }
    }

    // Offline straight-line fallback only if every routing server is unreachable.
    final double directKm = EvStation.distanceKmBetween(
      origin.latitude,
      origin.longitude,
      destination.latitude,
      destination.longitude,
    );
    return DrivingRoute(
      points: <LatLng>[origin, destination],
      distanceMeters: directKm * 1000,
      durationSeconds: (directKm / 30.0) * 3600,
      steps: <RouteStep>[
        RouteStep(
          instruction: 'เส้นทางประมาณการ (แตะปุ่ม Google Maps เพื่อนำทางเต็มรูปแบบ)',
          maneuverType: 'depart',
          modifier: 'straight',
          distanceMeters: directKm * 1000,
        ),
      ],
      isEstimatedFallback: true,
    );
  }

  static DrivingRoute? parseRouteJson(Map<String, dynamic> payload) {
    final List<dynamic> routes =
        payload['routes'] as List<dynamic>? ?? const <dynamic>[];
    if (routes.isEmpty) {
      return null;
    }

    final Map<String, dynamic> route = routes.first as Map<String, dynamic>;
    final Map<String, dynamic>? geometry =
        route['geometry'] as Map<String, dynamic>?;
    final List<dynamic> coords =
        geometry?['coordinates'] as List<dynamic>? ?? const <dynamic>[];

    final List<LatLng> points = <LatLng>[];
    for (final dynamic pair in coords) {
      if (pair is List<dynamic> && pair.length >= 2) {
        final double? lng = (pair[0] as num?)?.toDouble();
        final double? lat = (pair[1] as num?)?.toDouble();
        if (lat != null && lng != null) {
          points.add(LatLng(lat, lng));
        }
      }
    }

    if (points.length < 2) {
      return null;
    }

    final List<RouteStep> steps = <RouteStep>[];
    final List<dynamic> legs =
        route['legs'] as List<dynamic>? ?? const <dynamic>[];
    for (final dynamic leg in legs) {
      if (leg is! Map<String, dynamic>) {
        continue;
      }
      final List<dynamic> rawSteps =
          leg['steps'] as List<dynamic>? ?? const <dynamic>[];
      for (final dynamic s in rawSteps) {
        if (s is! Map<String, dynamic>) {
          continue;
        }
        final Map<String, dynamic> maneuver =
            (s['maneuver'] as Map<String, dynamic>?) ??
                const <String, dynamic>{};
        final String type = (maneuver['type'] as String?) ?? 'continue';
        final String modifier = (maneuver['modifier'] as String?) ?? 'straight';
        final String roadName = (s['name'] as String?)?.trim() ?? '';
        final double dist = (s['distance'] as num?)?.toDouble() ?? 0.0;

        steps.add(
          RouteStep(
            instruction: _formatThaiInstruction(type, modifier, roadName),
            maneuverType: type,
            modifier: modifier,
            distanceMeters: dist,
          ),
        );
      }
    }

    return DrivingRoute(
      points: points,
      distanceMeters: (route['distance'] as num?)?.toDouble() ?? 0.0,
      durationSeconds: (route['duration'] as num?)?.toDouble() ?? 0.0,
      steps: steps,
      isEstimatedFallback: false,
    );
  }

  static String _formatThaiInstruction(
    String type,
    String modifier,
    String roadName,
  ) {
    final String roadSuffix = roadName.isNotEmpty ? ' เข้าสู่ $roadName' : '';
    if (type == 'arrive') {
      return 'ถึงสถานีชาร์จ EV ปลายทาง';
    }
    if (type == 'roundabout' || type == 'rotary') {
      return 'เข้าวงเวียน$roadSuffix';
    }
    if (modifier.contains('uturn')) {
      return 'กลับรถ$roadSuffix';
    }
    if (modifier.contains('left')) {
      return 'เลี้ยวซ้าย$roadSuffix';
    }
    if (modifier.contains('right')) {
      return 'เลี้ยวขวา$roadSuffix';
    }
    if (type == 'depart') {
      return roadName.isNotEmpty ? 'ออกเดินทางตาม $roadName' : 'ออกเดินทางตรงไป';
    }
    return roadName.isNotEmpty ? 'ตรงไปตาม $roadName' : 'ตรงไปตามเส้นทาง';
  }

  void dispose() {
    _client.close();
  }
}
