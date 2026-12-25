import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../services/user_media_store.dart';

/// Represents a top-level browseable category displayed as a tab on
/// Android Auto (MediaBrowserService) and Apple CarPlay (CPTabBarTemplate).
class MediaCategory {
  const MediaCategory({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.sfSymbol,
    required this.items,
  });

  final String id;
  final String title;
  final String subtitle;

  /// SF Symbol name used for the tab icon on Apple CarPlay (iOS 14+).
  final String sfSymbol;

  final List<MediaItem> items;

  /// Browsable MediaItem representation for Android Auto's root menu.
  MediaItem toBrowsableMediaItem() {
    return MediaItem(
      id: id,
      title: title,
      album: subtitle,
      playable: false,
      extras: const <String, dynamic>{
        'android.media.browse.CONTENT_STYLE_BROWSABLE_HINT': 1,
        'android.media.browse.CONTENT_STYLE_PLAYABLE_HINT': 1,
      },
    );
  }
}

/// Central dynamic catalog shared across Phone UI, Android Auto, and Apple CarPlay.
///
/// Combines live stations fetched from [RadioDataSource], locally persisted
/// Favorites & Recent history from [UserMediaStore], and built-in offline
/// fallback podcasts/music so car screens always have playable content.
class GoCarCatalog {
  GoCarCatalog._();

  static const String radioCategoryId = 'cat_radio';
  static const String favoritesCategoryId = 'cat_favorites';
  static const String recentCategoryId = 'cat_recent';
  static const String curatedCategoryId = 'cat_curated';

  static UserMediaStore? _userStore;

  /// Live radio stations loaded from Radio Browser API (falls back to built-in).
  static final ValueNotifier<List<MediaItem>> liveRadioNotifier =
      ValueNotifier<List<MediaItem>>(fallbackRadioStations);

  static void attachUserStore(UserMediaStore store) {
    _userStore = store;
  }

  static void updateLiveRadioStations(List<MediaItem> stations) {
    if (stations.isEmpty) {
      return;
    }
    liveRadioNotifier.value = List<MediaItem>.unmodifiable(stations);
  }

  static final List<MediaItem> fallbackRadioStations = <MediaItem>[
    MediaItem(
      id: 'radio_groove_salad',
      album: 'GoCar Live Radio',
      title: 'Groove Salad Chill',
      artist: 'SomaFM • Ambient & Downtempo',
      artUri: Uri.parse('https://somafm.com/img3/groovesalad-400.jpg'),
      playable: true,
      extras: const <String, dynamic>{
        'url': 'https://ice1.somafm.com/groovesalad-128-mp3',
        'categoryId': radioCategoryId,
        'isLive': true,
      },
    ),
    MediaItem(
      id: 'radio_lush',
      album: 'GoCar Live Radio',
      title: 'Lush Vocals',
      artist: 'SomaFM • Mellow & Electronica',
      artUri: Uri.parse('https://somafm.com/img3/lush-400.jpg'),
      playable: true,
      extras: const <String, dynamic>{
        'url': 'https://ice1.somafm.com/lush-128-mp3',
        'categoryId': radioCategoryId,
        'isLive': true,
      },
    ),
    MediaItem(
      id: 'radio_defcon',
      album: 'GoCar Live Radio',
      title: 'DEF CON Radio',
      artist: 'SomaFM • Driving Synth & Beats',
      artUri: Uri.parse('https://somafm.com/img3/defcon-400.jpg'),
      playable: true,
      extras: const <String, dynamic>{
        'url': 'https://ice1.somafm.com/defcon-128-mp3',
        'categoryId': radioCategoryId,
        'isLive': true,
      },
    ),
  ];

  static const List<MediaItem> curatedItems = <MediaItem>[
    MediaItem(
      id: 'pod_ep_01',
      album: 'GoCar Tech Talk',
      title: 'EP.1 อนาคต EV และระบบเชื่อมต่อในรถยนต์',
      artist: 'GoCar Studio • Podcast',
      duration: Duration(minutes: 6, seconds: 12),
      playable: true,
      extras: <String, dynamic>{
        'url': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
        'categoryId': curatedCategoryId,
        'isLive': false,
      },
    ),
    MediaItem(
      id: 'pod_ep_02',
      album: 'GoCar Tech Talk',
      title: 'EP.2 เทคนิคขับรถทางไกลให้ปลอดภัยและไม่ล้า',
      artist: 'GoCar Studio • Podcast',
      duration: Duration(minutes: 7, seconds: 5),
      playable: true,
      extras: <String, dynamic>{
        'url': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-2.mp3',
        'categoryId': curatedCategoryId,
        'isLive': false,
      },
    ),
    MediaItem(
      id: 'track_highway_night',
      album: 'Night Drive Mix',
      title: 'Highway Midnight Cruise',
      artist: 'GoCar Curated • Driving Mix',
      duration: Duration(minutes: 5, seconds: 44),
      playable: true,
      extras: <String, dynamic>{
        'url': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-3.mp3',
        'categoryId': curatedCategoryId,
        'isLive': false,
      },
    ),
    MediaItem(
      id: 'track_morning_coffee',
      album: 'Morning Commute',
      title: 'Sunrise Expressway',
      artist: 'GoCar Curated • Driving Mix',
      duration: Duration(minutes: 5, seconds: 2),
      playable: true,
      extras: <String, dynamic>{
        'url': 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-4.mp3',
        'categoryId': curatedCategoryId,
        'isLive': false,
      },
    ),
  ];

  /// Exactly 4 top-level tabs — fits Apple CarPlay's maximum 4-tab audio rule.
  static List<MediaCategory> get categories {
    final List<MediaItem> favorites =
        _userStore?.favorites.value ?? const <MediaItem>[];
    final List<MediaItem> recents =
        _userStore?.recents.value ?? const <MediaItem>[];

    return <MediaCategory>[
      MediaCategory(
        id: radioCategoryId,
        title: 'วิทยุสด',
        subtitle: 'Live Radio API',
        sfSymbol: 'dot.radiowaves.left.and.right',
        items: liveRadioNotifier.value,
      ),
      MediaCategory(
        id: favoritesCategoryId,
        title: 'รายการโปรด',
        subtitle: 'Favorites',
        sfSymbol: 'heart.fill',
        items: favorites,
      ),
      MediaCategory(
        id: recentCategoryId,
        title: 'ฟังล่าสุด',
        subtitle: 'Recently Played',
        sfSymbol: 'clock.fill',
        items: recents,
      ),
      MediaCategory(
        id: curatedCategoryId,
        title: 'พอดแคสต์ & เพลง',
        subtitle: 'Driving Mix',
        sfSymbol: 'music.note.list',
        items: curatedItems,
      ),
    ];
  }

  static List<MediaItem> get allPlayableItems {
    final Map<String, MediaItem> uniqueById = <String, MediaItem>{};
    for (final MediaCategory cat in categories) {
      for (final MediaItem item in cat.items) {
        uniqueById[item.id] = item;
      }
    }
    for (final MediaItem fallback in fallbackRadioStations) {
      uniqueById.putIfAbsent(fallback.id, () => fallback);
    }
    return uniqueById.values.toList(growable: false);
  }

  /// Returns children for Android Auto MediaBrowserService hierarchy.
  static List<MediaItem> getChildren(String parentMediaId) {
    if (parentMediaId == AudioService.browsableRootId ||
        parentMediaId == 'root') {
      return categories
          .map((MediaCategory cat) => cat.toBrowsableMediaItem())
          .toList(growable: false);
    }

    for (final MediaCategory category in categories) {
      if (category.id == parentMediaId) {
        return category.items;
      }
    }
    return const <MediaItem>[];
  }

  /// Finds a single playable MediaItem by ID across live API, favorites, recents, and curated items.
  static MediaItem? findById(String mediaId) {
    for (final MediaItem item in allPlayableItems) {
      if (item.id == mediaId) {
        return item;
      }
    }
    return null;
  }

  /// Returns the list of sibling items in the same category as [mediaId].
  static List<MediaItem> getCategoryQueueForItem(String mediaId) {
    for (final MediaCategory category in categories) {
      if (category.items.any((MediaItem item) => item.id == mediaId)) {
        return category.items;
      }
    }
    return allPlayableItems;
  }

  /// Keyword search used by Phone UI and Android Auto Google Assistant voice commands.
  static List<MediaItem> search(String query) {
    final String normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return allPlayableItems;
    }

    return allPlayableItems.where((MediaItem item) {
      final String title = item.title.toLowerCase();
      final String artist = (item.artist ?? '').toLowerCase();
      final String album = (item.album ?? '').toLowerCase();
      return title.contains(normalized) ||
          artist.contains(normalized) ||
          album.contains(normalized);
    }).toList(growable: false);
  }

  /// Serializes the 4 categories into JSON-compatible maps for `CarPlaySceneDelegate.swift`.
  static List<Map<String, dynamic>> toCarPlayPayload() {
    return categories
        .map(
          (MediaCategory cat) => <String, dynamic>{
            'id': cat.id,
            'title': cat.title,
            'subtitle': cat.subtitle,
            'sfSymbol': cat.sfSymbol,
            'items': cat.items
                .map(
                  (MediaItem item) => <String, dynamic>{
                    'id': item.id,
                    'title': item.title,
                    'artist': item.artist ?? '',
                    'album': item.album ?? '',
                    'artUri': item.artUri?.toString(),
                    'isLive': item.extras?['isLive'] == true,
                  },
                )
                .toList(growable: false),
          },
        )
        .toList(growable: false);
  }
}
