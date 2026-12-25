import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:http/http.dart' as http;

/// Abstraction for fetching live radio streams.
///
/// Swap [RadioBrowserRepository] with your own backend API implementation
/// whenever you are ready to connect your private station catalog.
abstract class RadioDataSource {
  Future<List<MediaItem>> fetchThaiStations({int limit = 20});
  Future<List<MediaItem>> searchStations(String query, {int limit = 15});
}

/// Public, zero-API-key radio directory backed by https://www.radio-browser.info
class RadioBrowserRepository implements RadioDataSource {
  RadioBrowserRepository({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const List<String> _hosts = <String>[
    'de1.api.radio-browser.info',
    'at1.api.radio-browser.info',
    'fi1.api.radio-browser.info',
  ];

  static const Map<String, String> _headers = <String, String>{
    'User-Agent': 'GoCarAudioApp/1.1 (Flutter CarPlay/AndroidAuto)',
    'Accept': 'application/json',
  };

  @override
  Future<List<MediaItem>> fetchThaiStations({int limit = 20}) async {
    return _fetchWithFallback(
      path: '/json/stations/bycountrycodeexact/TH',
      queryParams: <String, String>{
        'hidebroken': 'true',
        'order': 'clickcount',
        'reverse': 'true',
        'limit': '$limit',
      },
    );
  }

  @override
  Future<List<MediaItem>> searchStations(String query, {int limit = 15}) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return fetchThaiStations(limit: limit);
    }
    return _fetchWithFallback(
      path: '/json/stations/byname/${Uri.encodeComponent(trimmed)}',
      queryParams: <String, String>{
        'hidebroken': 'true',
        'order': 'clickcount',
        'reverse': 'true',
        'limit': '$limit',
      },
    );
  }

  Future<List<MediaItem>> _fetchWithFallback({
    required String path,
    required Map<String, String> queryParams,
  }) async {
    for (final String host in _hosts) {
      try {
        final Uri uri = Uri.https(host, path, queryParams);
        final http.Response response = await _client
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 8));

        if (response.statusCode == 200) {
          final List<dynamic> decoded =
              jsonDecode(response.body) as List<dynamic>;
          final List<MediaItem> stations = _parseStations(decoded);
          if (stations.isNotEmpty) {
            return stations;
          }
        }
      } catch (_) {
        // Try the next mirror host.
      }
    }
    return const <MediaItem>[];
  }

  /// Parses Radio Browser JSON objects and keeps only HTTPS playable streams
  /// to comply with iOS App Transport Security and Android HTTPS policies.
  static List<MediaItem> parseRawJsonList(List<dynamic> rawList) =>
      _parseStations(rawList);

  static List<MediaItem> _parseStations(List<dynamic> rawList) {
    final List<MediaItem> results = <MediaItem>[];
    final Set<String> seenUrls = <String>{};

    for (final dynamic entry in rawList) {
      if (entry is! Map<String, dynamic>) {
        continue;
      }

      final String rawUrl =
          ((entry['url_resolved'] as String?)?.trim().isNotEmpty == true
                  ? entry['url_resolved'] as String
                  : (entry['url'] as String? ?? ''))
              .trim();

      // Require HTTPS streams for iOS CarPlay & Android Auto compliance.
      if (!rawUrl.startsWith('https://') || seenUrls.contains(rawUrl)) {
        continue;
      }

      final String name = (entry['name'] as String? ?? '').trim();
      if (name.isEmpty) {
        continue;
      }

      seenUrls.add(rawUrl);

      final String uuid = (entry['stationuuid'] as String? ?? '').trim();
      final String tags = (entry['tags'] as String? ?? '').trim();
      final String country = (entry['country'] as String? ?? 'Thailand').trim();
      final String favicon = (entry['favicon'] as String? ?? '').trim();
      final int bitrate = (entry['bitrate'] as num?)?.toInt() ?? 0;

      final String subtitle = <String>[
        if (country.isNotEmpty) country,
        if (tags.isNotEmpty) tags.split(',').take(2).join(' • '),
        if (bitrate > 0) '${bitrate}kbps',
      ].join(' • ');

      results.add(
        MediaItem(
          id: uuid.isNotEmpty ? 'rb_$uuid' : 'rb_${rawUrl.hashCode}',
          title: name,
          album: 'Live Radio',
          artist: subtitle.isNotEmpty ? subtitle : 'Online Radio Stream',
          artUri: favicon.startsWith('https://') ? Uri.tryParse(favicon) : null,
          playable: true,
          extras: <String, dynamic>{
            'url': rawUrl,
            'categoryId': 'cat_radio',
            'isLive': true,
            'source': 'radio-browser',
          },
        ),
      );
    }

    return results;
  }

  void dispose() {
    _client.close();
  }
}
