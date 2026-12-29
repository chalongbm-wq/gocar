import 'dart:convert';

import 'package:http/http.dart' as http;

class PlaceSearchResult {
  const PlaceSearchResult({
    required this.name,
    required this.displayName,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String displayName;
  final double latitude;
  final double longitude;
}

/// Free OpenStreetMap Nominatim place search tailored for Thailand areas
/// (districts, provinces, malls, landmarks) with instant local quick presets.
class NominatimPlaceSearchService {
  NominatimPlaceSearchService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const List<PlaceSearchResult> quickThailandAreas = <PlaceSearchResult>[
    PlaceSearchResult(
      name: 'สยาม / ปทุมวัน',
      displayName: 'กรุงเทพมหานคร (ใจกลางเมือง)',
      latitude: 13.7466,
      longitude: 100.5347,
    ),
    PlaceSearchResult(
      name: 'บางนา',
      displayName: 'บางนา-ตราด กรุงเทพฯ',
      latitude: 13.6682,
      longitude: 100.6350,
    ),
    PlaceSearchResult(
      name: 'รังสิต',
      displayName: 'ฟิวเจอร์พาร์ค รังสิต ปทุมธานี',
      latitude: 13.9892,
      longitude: 100.6177,
    ),
    PlaceSearchResult(
      name: 'พัทยา',
      displayName: 'เมืองพัทยา ชลบุรี',
      latitude: 12.9236,
      longitude: 100.8825,
    ),
    PlaceSearchResult(
      name: 'หัวหิน',
      displayName: 'หัวหิน ประจวบคีรีขันธ์',
      latitude: 12.5684,
      longitude: 99.9577,
    ),
    PlaceSearchResult(
      name: 'เชียงใหม่',
      displayName: 'เมืองเชียงใหม่',
      latitude: 18.7883,
      longitude: 98.9853,
    ),
    PlaceSearchResult(
      name: 'โคราช',
      displayName: 'เมืองนครราชสีมา',
      latitude: 14.9799,
      longitude: 102.0978,
    ),
    PlaceSearchResult(
      name: 'ภูเก็ต',
      displayName: 'เมืองภูเก็ต',
      latitude: 7.8804,
      longitude: 98.3923,
    ),
  ];

  Future<List<PlaceSearchResult>> searchPlaces(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return quickThailandAreas;
    }

    // Match instant local presets first.
    final String lower = trimmed.toLowerCase();
    final List<PlaceSearchResult> localMatches = quickThailandAreas
        .where(
          (PlaceSearchResult p) =>
              p.name.toLowerCase().contains(lower) ||
              p.displayName.toLowerCase().contains(lower),
        )
        .toList();

    try {
      final Uri uri = Uri.https(
        'nominatim.openstreetmap.org',
        '/search',
        <String, String>{
          'q': trimmed,
          'format': 'json',
          'limit': '6',
          'countrycodes': 'th',
          'accept-language': 'th,en',
        },
      );

      final http.Response response = await _client.get(
        uri,
        headers: const <String, String>{
          'User-Agent': 'GoCarApp/1.3 (com.gocar.app)',
          'Accept': 'application/json',
        },
      ).timeout(const Duration(seconds: 7));

      if (response.statusCode == 200) {
        final List<dynamic> decoded =
            jsonDecode(response.body) as List<dynamic>;
        final List<PlaceSearchResult> remote = parseJsonList(decoded);
        if (remote.isNotEmpty) {
          return remote;
        }
      }
    } catch (_) {
      // Fall back to local preset matches if offline.
    }

    return localMatches;
  }

  static List<PlaceSearchResult> parseJsonList(List<dynamic> rawList) {
    final List<PlaceSearchResult> results = <PlaceSearchResult>[];
    for (final dynamic item in rawList) {
      if (item is! Map<String, dynamic>) {
        continue;
      }
      final double? lat = double.tryParse(item['lat']?.toString() ?? '');
      final double? lon = double.tryParse(item['lon']?.toString() ?? '');
      if (lat == null || lon == null) {
        continue;
      }
      final String display = (item['display_name'] as String?)?.trim() ?? '';
      final String name = (item['name'] as String?)?.trim().isNotEmpty == true
          ? (item['name'] as String).trim()
          : (display.isNotEmpty ? display.split(',').first.trim() : 'ตำแหน่ง');
      results.add(
        PlaceSearchResult(
          name: name,
          displayName: display.isNotEmpty ? display : name,
          latitude: lat,
          longitude: lon,
        ),
      );
    }
    return results;
  }

  void dispose() {
    _client.close();
  }
}
