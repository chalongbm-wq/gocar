import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user Favorites and Recently Played tracks/stations locally so
/// both Phone UI, Android Auto, and Apple CarPlay stay in sync across restarts.
class UserMediaStore {
  static const String _favoritesKey = 'gocar_favorites_v1';
  static const String _recentsKey = 'gocar_recents_v1';
  static const int maxRecentItems = 15;

  final ValueNotifier<List<MediaItem>> favorites =
      ValueNotifier<List<MediaItem>>(const <MediaItem>[]);
  final ValueNotifier<List<MediaItem>> recents =
      ValueNotifier<List<MediaItem>>(const <MediaItem>[]);

  SharedPreferences? _prefs;
  VoidCallback? onChanged;

  Future<void> load([SharedPreferences? preferences]) async {
    _prefs = preferences ?? await SharedPreferences.getInstance();
    favorites.value = _decodeList(_prefs?.getString(_favoritesKey));
    recents.value = _decodeList(_prefs?.getString(_recentsKey));
  }

  bool isFavorite(String mediaId) {
    return favorites.value.any((MediaItem item) => item.id == mediaId);
  }

  Future<bool> toggleFavorite(MediaItem item) async {
    final List<MediaItem> next = List<MediaItem>.from(favorites.value);
    final int existingIndex =
        next.indexWhere((MediaItem element) => element.id == item.id);

    final bool added;
    if (existingIndex >= 0) {
      next.removeAt(existingIndex);
      added = false;
    } else {
      next.insert(0, item);
      added = true;
    }

    favorites.value = List<MediaItem>.unmodifiable(next);
    await _prefs?.setString(_favoritesKey, _encodeList(next));
    onChanged?.call();
    return added;
  }

  Future<void> recordPlayed(MediaItem item) async {
    final List<MediaItem> next = List<MediaItem>.from(recents.value)
      ..removeWhere((MediaItem element) => element.id == item.id)
      ..insert(0, item);

    if (next.length > maxRecentItems) {
      next.removeRange(maxRecentItems, next.length);
    }

    recents.value = List<MediaItem>.unmodifiable(next);
    await _prefs?.setString(_recentsKey, _encodeList(next));
    onChanged?.call();
  }

  Future<void> clearRecents() async {
    recents.value = const <MediaItem>[];
    await _prefs?.remove(_recentsKey);
    onChanged?.call();
  }

  static String _encodeList(List<MediaItem> items) {
    final List<Map<String, dynamic>> raw = items
        .map(
          (MediaItem item) => <String, dynamic>{
            'id': item.id,
            'title': item.title,
            'album': item.album,
            'artist': item.artist,
            'artUri': item.artUri?.toString(),
            'durationMs': item.duration?.inMilliseconds,
            'url': item.extras?['url'],
            'categoryId': item.extras?['categoryId'],
            'isLive': item.extras?['isLive'] == true,
          },
        )
        .toList(growable: false);
    return jsonEncode(raw);
  }

  static List<MediaItem> _decodeList(String? jsonStr) {
    if (jsonStr == null || jsonStr.isEmpty) {
      return const <MediaItem>[];
    }
    try {
      final List<dynamic> decoded = jsonDecode(jsonStr) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> map) {
            final int? durationMs = (map['durationMs'] as num?)?.toInt();
            final String? art = map['artUri'] as String?;
            return MediaItem(
              id: map['id'] as String? ?? '',
              title: map['title'] as String? ?? '',
              album: map['album'] as String?,
              artist: map['artist'] as String?,
              artUri: art != null ? Uri.tryParse(art) : null,
              duration:
                  durationMs != null ? Duration(milliseconds: durationMs) : null,
              playable: true,
              extras: <String, dynamic>{
                'url': map['url'],
                'categoryId': map['categoryId'] ?? 'cat_radio',
                'isLive': map['isLive'] == true,
              },
            );
          })
          .where((MediaItem item) => item.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <MediaItem>[];
    }
  }

  void dispose() {
    favorites.dispose();
    recents.dispose();
  }
}
