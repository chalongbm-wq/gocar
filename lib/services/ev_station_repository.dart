import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/ev_station.dart';

/// Abstraction for EV charging station POI lookup.
///
/// Replace [PublicEvStationRepository] with your own charging network API
/// (e.g., OCPI / OCPP backend) without changing UI or CarPlay/Android Auto layers.
abstract class EvStationDataSource {
  Future<List<EvStation>> fetchNearbyStations({
    required double latitude,
    required double longitude,
    double radiusKm = 15.0,
  });
}

/// Fetches nearby EV charging stations using:
/// 1. OpenChargeMap API (if [openChargeMapApiKey] is provided)
/// 2. OpenStreetMap Overpass API (100% free, zero API key required)
/// 3. Built-in Thailand EV fallback dataset if offline or rate-limited
class PublicEvStationRepository implements EvStationDataSource {
  PublicEvStationRepository({
    http.Client? client,
    this.openChargeMapApiKey,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String? openChargeMapApiKey;

  /// Default center (Bangkok) used when GPS permission is unavailable.
  static const double defaultBangkokLat = 13.7563;
  static const double defaultBangkokLng = 100.5018;

  static const List<EvStation> fallbackThailandStations = <EvStation>[
    EvStation(
      id: 'ev_th_centralworld',
      name: 'Tesla Supercharger & EV Hub — centralwOrld',
      operatorName: 'Tesla / EA Anywhere',
      address: 'ถ.ราชดำริ ปทุมวัน กรุงเทพฯ',
      latitude: 13.7466,
      longitude: 100.5393,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 250,
    ),
    EvStation(
      id: 'ev_th_ptt_vibhavadi',
      name: 'PTT EV Station PluZ — วิภาวดีรังสิต',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.วิภาวดีรังสิต จตุจักร กรุงเทพฯ',
      latitude: 13.8161,
      longitude: 100.5612,
      connectors: <String>['CCS2', 'CHAdeMO', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_pea_volta_rama9',
      name: 'PEA VOLTA — พระราม 9',
      operatorName: 'PEA VOLTA',
      address: 'ถ.พระราม 9 ห้วยขวาง กรุงเทพฯ',
      latitude: 13.7582,
      longitude: 100.5665,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_elexa_bangna',
      name: 'EleXA EGAT — บางนา-ตราด',
      operatorName: 'EleXA by EGAT',
      address: 'ถ.บางนา-ตราด บางนา กรุงเทพฯ',
      latitude: 13.6682,
      longitude: 100.6350,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 125,
    ),
    EvStation(
      id: 'ev_th_siam_paragon',
      name: 'EA Anywhere — Siam Paragon',
      operatorName: 'EA Anywhere',
      address: 'ถ.พระราม 1 ปทุมวัน กรุงเทพฯ',
      latitude: 13.7462,
      longitude: 100.5347,
      connectors: <String>['Type 2'],
      maxPowerKw: 22,
    ),
  ];

  @override
  Future<List<EvStation>> fetchNearbyStations({
    required double latitude,
    required double longitude,
    double radiusKm = 15.0,
  }) async {
    List<EvStation> stations = const <EvStation>[];

    if (openChargeMapApiKey != null && openChargeMapApiKey!.isNotEmpty) {
      stations = await _fetchFromOpenChargeMap(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
      );
    }

    if (stations.isEmpty) {
      stations = await _fetchFromOverpass(
        latitude: latitude,
        longitude: longitude,
        radiusMeters: (radiusKm * 1000).round(),
      );
    }

    if (stations.isEmpty) {
      stations = fallbackThailandStations;
    }

    final List<EvStation> sorted = stations
        .map((EvStation s) => s.withDistanceFrom(latitude, longitude))
        .toList()
      ..sort(
        (EvStation a, EvStation b) =>
            (a.distanceKm ?? 9999).compareTo(b.distanceKm ?? 9999),
      );

    return sorted;
  }

  Future<List<EvStation>> _fetchFromOpenChargeMap({
    required double latitude,
    required double longitude,
    required double radiusKm,
  }) async {
    try {
      final Uri uri = Uri.https(
        'api.openchargemap.io',
        '/v3/poi',
        <String, String>{
          'output': 'json',
          'latitude': latitude.toStringAsFixed(5),
          'longitude': longitude.toStringAsFixed(5),
          'distance': radiusKm.toStringAsFixed(1),
          'distanceunit': 'KM',
          'maxresults': '25',
          'compact': 'true',
          'verbose': 'false',
          'key': openChargeMapApiKey!,
        },
      );

      final http.Response response =
          await _client.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        return const <EvStation>[];
      }

      final List<dynamic> decoded = jsonDecode(response.body) as List<dynamic>;
      return parseOpenChargeMapJson(decoded);
    } catch (_) {
      return const <EvStation>[];
    }
  }

  Future<List<EvStation>> _fetchFromOverpass({
    required double latitude,
    required double longitude,
    required int radiusMeters,
  }) async {
    try {
      final String query =
          '[out:json][timeout:8];node["amenity"="charging_station"]'
          '(around:$radiusMeters,$latitude,$longitude);out 25;';

      final Uri uri = Uri.https('overpass-api.de', '/api/interpreter');
      final http.Response response = await _client
          .post(
            uri,
            headers: const <String, String>{
              'Content-Type': 'application/x-www-form-urlencoded',
              'User-Agent': 'GoCarApp/1.1 (Flutter CarPlay/AndroidAuto)',
            },
            body: <String, String>{'data': query},
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        return const <EvStation>[];
      }

      final Map<String, dynamic> decoded =
          jsonDecode(response.body) as Map<String, dynamic>;
      return parseOverpassJson(decoded);
    } catch (_) {
      return const <EvStation>[];
    }
  }

  /// Parses OpenStreetMap Overpass API JSON into [EvStation] records.
  static List<EvStation> parseOverpassJson(Map<String, dynamic> payload) {
    final List<dynamic> elements =
        payload['elements'] as List<dynamic>? ?? const <dynamic>[];
    final List<EvStation> results = <EvStation>[];

    for (final dynamic el in elements) {
      if (el is! Map<String, dynamic>) {
        continue;
      }
      final double? lat = (el['lat'] as num?)?.toDouble();
      final double? lon = (el['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) {
        continue;
      }

      final Map<String, dynamic> tags =
          (el['tags'] as Map<String, dynamic>?) ?? const <String, dynamic>{};

      final String name = (tags['name'] as String?)?.trim() ??
          (tags['operator'] as String?)?.trim() ??
          'EV Charging Station';
      final String operatorName =
          (tags['operator'] as String?)?.trim() ?? 'EV Network';
      final String address = <String>[
        if ((tags['addr:street'] as String?)?.isNotEmpty == true)
          tags['addr:street'] as String,
        if ((tags['addr:city'] as String?)?.isNotEmpty == true)
          tags['addr:city'] as String,
      ].join(', ');

      final List<String> connectors = <String>[
        if (tags['socket:type2_combo'] != null) 'CCS2',
        if (tags['socket:type2'] != null) 'Type 2',
        if (tags['socket:chademo'] != null) 'CHAdeMO',
      ];
      if (connectors.isEmpty) {
        connectors.add('CCS2 / Type 2');
      }

      final int? powerKw = _extractPowerKw(
        tags['socket:type2_combo:output'] as String? ??
            tags['socket:type2:output'] as String? ??
            tags['capacity'] as String?,
      );

      results.add(
        EvStation(
          id: 'osm_${el['id']}',
          name: name,
          operatorName: operatorName,
          address: address.isNotEmpty
              ? address
              : '${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)}',
          latitude: lat,
          longitude: lon,
          connectors: connectors,
          maxPowerKw: powerKw,
        ),
      );
    }
    return results;
  }

  /// Parses OpenChargeMap v3 POI JSON into [EvStation] records.
  static List<EvStation> parseOpenChargeMapJson(List<dynamic> list) {
    final List<EvStation> results = <EvStation>[];
    for (final dynamic raw in list) {
      if (raw is! Map<String, dynamic>) {
        continue;
      }
      final Map<String, dynamic>? addr =
          raw['AddressInfo'] as Map<String, dynamic>?;
      final double? lat = (addr?['Latitude'] as num?)?.toDouble();
      final double? lon = (addr?['Longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) {
        continue;
      }

      int? maxKw;
      final List<dynamic> conns =
          raw['Connections'] as List<dynamic>? ?? const <dynamic>[];
      for (final dynamic conn in conns) {
        if (conn is Map<String, dynamic>) {
          final int? kw = (conn['PowerKW'] as num?)?.round();
          if (kw != null && (maxKw == null || kw > maxKw)) {
            maxKw = kw;
          }
        }
      }

      results.add(
        EvStation(
          id: 'ocm_${raw['ID']}',
          name: (addr?['Title'] as String?) ?? 'EV Charging Station',
          operatorName: 'OpenChargeMap',
          address: (addr?['AddressLine1'] as String?) ??
              (addr?['Town'] as String?) ??
              '${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)}',
          latitude: lat,
          longitude: lon,
          connectors: const <String>['CCS2', 'Type 2'],
          maxPowerKw: maxKw,
        ),
      );
    }
    return results;
  }

  static int? _extractPowerKw(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final RegExpMatch? match = RegExp(r'(\d+)').firstMatch(raw);
    if (match == null) {
      return null;
    }
    return int.tryParse(match.group(1) ?? '');
  }

  void dispose() {
    _client.close();
  }
}
