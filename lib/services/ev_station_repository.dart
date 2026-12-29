import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/ev_station.dart';

/// Supported EV Charging brand filters for Thailand.
class EvBrandOption {
  const EvBrandOption({
    required this.key,
    required this.label,
    required this.keywords,
  });

  final String key;
  final String label;
  final List<String> keywords;
}

/// Abstraction for EV charging station POI lookup.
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
/// 3. Curated Thailand nationwide EV hubs merged in for rich brand coverage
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

  static const List<EvBrandOption> brandOptions = <EvBrandOption>[
    EvBrandOption(key: 'all', label: 'ทุกแบรนด์', keywords: <String>[]),
    EvBrandOption(
      key: 'ptt',
      label: 'PTT PluZ',
      keywords: <String>['ptt', 'pluz', 'or ev'],
    ),
    EvBrandOption(
      key: 'pea',
      label: 'PEA VOLTA',
      keywords: <String>['pea', 'volta'],
    ),
    EvBrandOption(
      key: 'ea',
      label: 'EA Anywhere',
      keywords: <String>['ea anywhere', 'ea ', 'energy absolute'],
    ),
    EvBrandOption(
      key: 'elexa',
      label: 'EleXA',
      keywords: <String>['elexa', 'egat'],
    ),
    EvBrandOption(
      key: 'tesla',
      label: 'Tesla',
      keywords: <String>['tesla', 'supercharger'],
    ),
    EvBrandOption(
      key: 'rever',
      label: 'RÊVERSharger',
      keywords: <String>['rêver', 'rever', 'byd', 'sharger'],
    ),
    EvBrandOption(
      key: 'evolt',
      label: 'EVolt',
      keywords: <String>['evolt'],
    ),
    EvBrandOption(
      key: 'altervim',
      label: 'Altervim / MG',
      keywords: <String>['altervim', 'mg super', 'mg ', 'lotus'],
    ),
  ];

  /// Returns true if [station] matches the selected [brandKey].
  static bool matchesBrand(EvStation station, String brandKey) {
    if (brandKey == 'all' || brandKey.isEmpty) {
      return true;
    }
    final EvBrandOption? option = brandOptions
        .where((EvBrandOption b) => b.key == brandKey)
        .firstOrNull;
    if (option == null || option.keywords.isEmpty) {
      return true;
    }
    final String haystack =
        '${station.name} ${station.operatorName} ${station.address}'
            .toLowerCase();
    return option.keywords.any((String kw) => haystack.contains(kw));
  }

  /// Detects if a user search query directly names a charging brand.
  static String? detectBrandKeyFromQuery(String query) {
    final String lower = query.trim().toLowerCase();
    if (lower.isEmpty) {
      return null;
    }
    for (final EvBrandOption opt in brandOptions) {
      if (opt.key == 'all') {
        continue;
      }
      if (opt.label.toLowerCase().contains(lower) ||
          opt.keywords.any((String kw) => lower.contains(kw.trim()))) {
        return opt.key;
      }
    }
    return null;
  }

  static const List<EvStation> fallbackThailandStations = <EvStation>[
    // Bangkok & Metro
    EvStation(
      id: 'ev_th_centralworld',
      name: 'Tesla Supercharger — centralwOrld',
      operatorName: 'Tesla Supercharger',
      address: 'ถ.ราชดำริ ปทุมวัน กรุงเทพฯ',
      latitude: 13.7466,
      longitude: 100.5393,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 250,
    ),
    EvStation(
      id: 'ev_th_reversharger_rama4',
      name: 'RÊVERSharger — พระราม 4',
      operatorName: 'RÊVERSharger',
      address: 'ถ.พระราม 4 คลองเตย กรุงเทพฯ',
      latitude: 13.7224,
      longitude: 100.5582,
      connectors: <String>['CCS2'],
      maxPowerKw: 160,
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
      id: 'ev_th_altervim_bangna',
      name: 'Altervim Super Charge — โลตัส บางนา',
      operatorName: 'Altervim Super Charge',
      address: 'ถ.บางนา-ตราด กม.8 สมุทรปราการ',
      latitude: 13.6531,
      longitude: 100.6789,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 150,
    ),
    EvStation(
      id: 'ev_th_evolt_iconsiam',
      name: 'EVolt DC Fast — ICONSIAM',
      operatorName: 'EVolt',
      address: 'ถ.เจริญนคร คลองสาน กรุงเทพฯ',
      latitude: 13.7267,
      longitude: 100.5105,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 60,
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
    EvStation(
      id: 'ev_th_samyan_mitrtown',
      name: 'EA Anywhere AC — สามย่านมิตรทาวน์',
      operatorName: 'EA Anywhere',
      address: 'ถ.พระราม 4 ปทุมวัน กรุงเทพฯ',
      latitude: 13.7336,
      longitude: 100.5285,
      connectors: <String>['Type 2'],
      maxPowerKw: 22,
    ),
    EvStation(
      id: 'ev_th_rangsit_future',
      name: 'PTT EV Station PluZ — ฟิวเจอร์พาร์ค รังสิต',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.พหลโยธิน รังสิต ปทุมธานี',
      latitude: 13.9892,
      longitude: 100.6177,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_rangsit_pea',
      name: 'PEA VOLTA — รังสิต-นครนายก',
      operatorName: 'PEA VOLTA',
      address: 'ถ.รังสิต-นครนายก ปทุมธานี',
      latitude: 13.9945,
      longitude: 100.6420,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    // East Bangkok (Bueng Kum, Bang Kapi, Ramintra, Kaset-Nawamin, Lat Phrao, Ramkhamhaeng, Srinakarin)
    EvStation(
      id: 'ev_th_fashion_island',
      name: 'EleXA EGAT — แฟชั่นไอส์แลนด์ รามอินทรา',
      operatorName: 'EleXA by EGAT',
      address: 'ถ.รามอินทรา คันนายาว กรุงเทพฯ',
      latitude: 13.8255,
      longitude: 100.6788,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 125,
    ),
    EvStation(
      id: 'ev_th_themall_bangkapi',
      name: 'PEA VOLTA — เดอะมอลล์ไลฟ์สโตร์ บางกะปิ',
      operatorName: 'PEA VOLTA',
      address: 'ถ.ลาดพร้าว บางกะปิ กรุงเทพฯ',
      latitude: 13.7660,
      longitude: 100.6431,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_ptt_serithai',
      name: 'PTT EV Station PluZ — เสรีไทย บึงกุ่ม',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.เสรีไทย บึงกุ่ม กรุงเทพฯ',
      latitude: 13.7886,
      longitude: 100.6745,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_ptt_kaset_nawamin',
      name: 'PTT EV Station PluZ — เกษตร-นวมินทร์',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.ประเสริฐมนูกิจ บึงกุ่ม กรุงเทพฯ',
      latitude: 13.8240,
      longitude: 100.6315,
      connectors: <String>['CCS2', 'CHAdeMO', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_eastville_evolt',
      name: 'EVolt DC Fast — Central EastVille',
      operatorName: 'EVolt',
      address: 'ถ.ประดิษฐ์มนูธรรม ลาดพร้าว กรุงเทพฯ',
      latitude: 13.8045,
      longitude: 100.6137,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_rever_ramkhamhaeng',
      name: 'RÊVERSharger — รามคำแหง สะพานสูง',
      operatorName: 'RÊVERSharger',
      address: 'ถ.รามคำแหง สะพานสูง กรุงเทพฯ',
      latitude: 13.7764,
      longitude: 100.6849,
      connectors: <String>['CCS2'],
      maxPowerKw: 160,
    ),
    EvStation(
      id: 'ev_th_altervim_ramintra',
      name: 'Altervim Super Charge — โลตัส รามอินทรา',
      operatorName: 'Altervim Super Charge',
      address: 'ถ.ประดิษฐ์มนูธรรม ลาดพร้าว กรุงเทพฯ',
      latitude: 13.8211,
      longitude: 100.6258,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 150,
    ),
    EvStation(
      id: 'ev_th_ptt_latphrao101',
      name: 'PTT EV Station PluZ — ลาดพร้าว 101',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.ลาดพร้าว วังทองหลาง กรุงเทพฯ',
      latitude: 13.7820,
      longitude: 100.6292,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_tesla_megabangna',
      name: 'Tesla Supercharger — Mega Bangna',
      operatorName: 'Tesla Supercharger',
      address: 'ถ.บางนา-ตราด กม.8 สมุทรปราการ',
      latitude: 13.6463,
      longitude: 100.6801,
      connectors: <String>['CCS2'],
      maxPowerKw: 250,
    ),
    EvStation(
      id: 'ev_th_pea_minburi',
      name: 'PEA VOLTA — มีนบุรี สุวินทวงศ์',
      operatorName: 'PEA VOLTA',
      address: 'ถ.สุวินทวงศ์ มีนบุรี กรุงเทพฯ',
      latitude: 13.8132,
      longitude: 100.7308,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_ptt_srinakarin',
      name: 'PTT EV Station PluZ — ศรีนครินทร์ ซีคอนสแควร์',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.ศรีนครินทร์ ประเวศ กรุงเทพฯ',
      latitude: 13.6941,
      longitude: 100.6480,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    // Pattaya / Chonburi
    EvStation(
      id: 'ev_th_pattaya_tesla',
      name: 'Tesla Supercharger — Central Pattaya',
      operatorName: 'Tesla Supercharger',
      address: 'ถ.เลียบชายหาด พัทยา ชลบุรี',
      latitude: 12.9349,
      longitude: 100.8832,
      connectors: <String>['CCS2'],
      maxPowerKw: 250,
    ),
    EvStation(
      id: 'ev_th_pattaya_ptt',
      name: 'PTT EV Station PluZ — พัทยาเหนือ',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.สุขุมวิท พัทยา ชลบุรี',
      latitude: 12.9510,
      longitude: 100.9035,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_pattaya_pea',
      name: 'PEA VOLTA — พัทยาใต้',
      operatorName: 'PEA VOLTA',
      address: 'ถ.สุขุมวิท พัทยาใต้ ชลบุรี',
      latitude: 12.9052,
      longitude: 100.8960,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    // Hua Hin
    EvStation(
      id: 'ev_th_huahin_ptt',
      name: 'PTT EV Station PluZ — หัวหิน',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.เพชรเกษม หัวหิน ประจวบคีรีขันธ์',
      latitude: 12.5712,
      longitude: 99.9540,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_huahin_elexa',
      name: 'EleXA EGAT — บลูพอร์ต หัวหิน',
      operatorName: 'EleXA by EGAT',
      address: 'ถ.เพชรเกษม หัวหิน ประจวบคีรีขันธ์',
      latitude: 12.5508,
      longitude: 99.9616,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 125,
    ),
    // Chiang Mai
    EvStation(
      id: 'ev_th_cnx_tesla',
      name: 'Tesla Supercharger — Central Chiangmai',
      operatorName: 'Tesla Supercharger',
      address: 'ถ.ซุปเปอร์ไฮเวย์ เมืองเชียงใหม่',
      latitude: 18.8070,
      longitude: 99.0176,
      connectors: <String>['CCS2'],
      maxPowerKw: 250,
    ),
    EvStation(
      id: 'ev_th_cnx_pea',
      name: 'PEA VOLTA — เชียงใหม่ นิมมาน',
      operatorName: 'PEA VOLTA',
      address: 'ถ.นิมมานเหมินท์ เมืองเชียงใหม่',
      latitude: 18.7966,
      longitude: 98.9675,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_cnx_ptt',
      name: 'PTT EV Station PluZ — หางดง เชียงใหม่',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.เชียงใหม่-หางดง เชียงใหม่',
      latitude: 18.7540,
      longitude: 98.9671,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    // Korat
    EvStation(
      id: 'ev_th_korat_ptt',
      name: 'PTT EV Station PluZ — มิตรภาพ โคราช',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.มิตรภาพ เมืองนครราชสีมา',
      latitude: 14.9809,
      longitude: 102.0760,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_korat_elexa',
      name: 'EleXA EGAT — เดอะมอลล์ โคราช',
      operatorName: 'EleXA by EGAT',
      address: 'ถ.มิตรภาพ เมืองนครราชสีมา',
      latitude: 14.9794,
      longitude: 102.0758,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 125,
    ),
    // Phuket
    EvStation(
      id: 'ev_th_phuket_ptt',
      name: 'PTT EV Station PluZ — เซ็นทรัล ภูเก็ต',
      operatorName: 'OR EV Station PluZ',
      address: 'ถ.วิชิตสงคราม เมืองภูเก็ต',
      latitude: 7.8913,
      longitude: 98.3687,
      connectors: <String>['CCS2', 'Type 2'],
      maxPowerKw: 120,
    ),
    EvStation(
      id: 'ev_th_phuket_rever',
      name: 'RÊVERSharger — ภูเก็ต บายพาส',
      operatorName: 'RÊVERSharger',
      address: 'ถ.เฉลิมพระเกียรติ ร.9 เมืองภูเก็ต',
      latitude: 7.9114,
      longitude: 98.3698,
      connectors: <String>['CCS2'],
      maxPowerKw: 160,
    ),
  ];

  @override
  Future<List<EvStation>> fetchNearbyStations({
    required double latitude,
    required double longitude,
    double radiusKm = 25.0,
  }) async {
    List<EvStation> remoteStations = const <EvStation>[];

    if (openChargeMapApiKey != null && openChargeMapApiKey!.isNotEmpty) {
      remoteStations = await _fetchFromOpenChargeMap(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
      );
    }

    if (remoteStations.isEmpty) {
      remoteStations = await _fetchFromOverpass(
        latitude: latitude,
        longitude: longitude,
        radiusMeters: (radiusKm * 1000).round(),
      );
    }

    final List<EvStation> merged = <EvStation>[];
    for (final EvStation hub in fallbackThailandStations) {
      final double dist = EvStation.distanceKmBetween(
        latitude,
        longitude,
        hub.latitude,
        hub.longitude,
      );
      if (dist <= 60.0 || remoteStations.isEmpty) {
        merged.add(hub);
      }
    }

    for (final EvStation remote in remoteStations) {
      final bool nearExisting = merged.any(
        (EvStation existing) =>
            EvStation.distanceKmBetween(
              existing.latitude,
              existing.longitude,
              remote.latitude,
              remote.longitude,
            ) <
            0.25,
      );
      if (!nearExisting) {
        merged.add(remote);
      }
    }

    final List<EvStation> sorted = merged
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
    // Query nodes, ways, AND relations (nwr) so malls & fuel-station polygons are included!
    final String query =
        '[out:json][timeout:10];nwr["amenity"="charging_station"]'
        '(around:$radiusMeters,$latitude,$longitude);out center 150;';

    const List<String> mirrors = <String>[
      'overpass-api.de',
      'overpass.kumi.systems',
      'z.overpass-api.de',
    ];

    for (final String host in mirrors) {
      try {
        final Uri uri = Uri.https(host, '/api/interpreter');
        final http.Response response = await _client
            .post(
              uri,
              headers: const <String, String>{
                'Content-Type': 'application/x-www-form-urlencoded',
                'User-Agent': 'GoCarApp/1.3 (com.gocar.app)',
              },
              body: <String, String>{'data': query},
            )
            .timeout(const Duration(seconds: 12));

        if (response.statusCode == 200) {
          final Map<String, dynamic> decoded =
              jsonDecode(response.body) as Map<String, dynamic>;
          final List<EvStation> parsed = parseOverpassJson(decoded);
          if (parsed.isNotEmpty) {
            return parsed;
          }
        }
      } catch (_) {
        // Try next Overpass mirror.
      }
    }
    return const <EvStation>[];
  }

  /// Parses OpenStreetMap Overpass API JSON (both `node` and `way`/`relation` center) into [EvStation].
  static List<EvStation> parseOverpassJson(Map<String, dynamic> payload) {
    final List<dynamic> elements =
        payload['elements'] as List<dynamic>? ?? const <dynamic>[];
    final List<EvStation> results = <EvStation>[];

    for (final dynamic el in elements) {
      if (el is! Map<String, dynamic>) {
        continue;
      }
      final Map<String, dynamic>? center =
          el['center'] as Map<String, dynamic>?;
      final double? lat =
          (el['lat'] as num?)?.toDouble() ?? (center?['lat'] as num?)?.toDouble();
      final double? lon =
          (el['lon'] as num?)?.toDouble() ?? (center?['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) {
        continue;
      }

      final Map<String, dynamic> tags =
          (el['tags'] as Map<String, dynamic>?) ?? const <String, dynamic>{};

      final String rawName = (tags['name'] as String?)?.trim() ??
          (tags['name:th'] as String?)?.trim() ??
          (tags['name:en'] as String?)?.trim() ??
          '';
      final String operatorName = (tags['operator'] as String?)?.trim() ??
          (tags['brand'] as String?)?.trim() ??
          'EV Public Network';

      final String name = rawName.isNotEmpty
          ? rawName
          : (operatorName != 'EV Public Network'
              ? '$operatorName EV Station'
              : 'จุดชาร์จ EV สาธารณะ');

      final String address = <String>[
        if ((tags['addr:street'] as String?)?.isNotEmpty == true)
          tags['addr:street'] as String,
        if ((tags['addr:district'] as String?)?.isNotEmpty == true)
          tags['addr:district'] as String,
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
            tags['socket:chademo:output'] as String? ??
            tags['socket:type2:output'] as String? ??
            tags['maxpower'] as String?,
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
    final int? value = int.tryParse(match.group(1) ?? '');
    if (value == null || value < 3) {
      return null;
    }
    return value;
  }

  void dispose() {
    _client.close();
  }
}
