import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gocar/models/ev_station.dart';
import 'package:gocar/models/media_catalog.dart';
import 'package:gocar/services/driving_state_service.dart';
import 'package:gocar/services/ev_station_repository.dart';
import 'package:gocar/services/radio_repository.dart';
import 'package:gocar/services/user_media_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('GoCarCatalog & UserMediaStore', () {
    test('exposes 4 top-level tabs fitting Apple CarPlay audio limit', () {
      final List<MediaItem> rootItems =
          GoCarCatalog.getChildren(AudioService.browsableRootId);

      expect(rootItems.length, 4);
      for (final MediaItem item in rootItems) {
        expect(item.playable, isFalse);
      }

      final List<Map<String, dynamic>> payload = GoCarCatalog.toCarPlayPayload();
      expect(payload.length, lessThanOrEqualTo(4));
    });

    test('persists Favorites and Recently Played in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final UserMediaStore store = UserMediaStore();
      await store.load();
      GoCarCatalog.attachUserStore(store);

      final MediaItem sample = GoCarCatalog.fallbackRadioStations.first;

      expect(store.isFavorite(sample.id), isFalse);
      await store.toggleFavorite(sample);
      expect(store.isFavorite(sample.id), isTrue);
      expect(
        GoCarCatalog.getChildren(GoCarCatalog.favoritesCategoryId).first.id,
        sample.id,
      );

      await store.recordPlayed(sample);
      expect(
        GoCarCatalog.getChildren(GoCarCatalog.recentCategoryId).first.id,
        sample.id,
      );

      // Reload into a fresh store to verify persistence.
      final UserMediaStore reloaded = UserMediaStore();
      await reloaded.load();
      expect(reloaded.isFavorite(sample.id), isTrue);
      expect(reloaded.recents.value.first.id, sample.id);
    });
  });

  group('RadioBrowserRepository', () {
    test('parses valid HTTPS streams and ignores insecure HTTP streams', () {
      final List<MediaItem> items = RadioBrowserRepository.parseRawJsonList(
        <dynamic>[
          <String, dynamic>{
            'stationuuid': 'th-1',
            'name': 'Cool Fahrenheit Test',
            'url_resolved': 'https://stream.example.com/cool.mp3',
            'country': 'Thailand',
            'tags': 'pop,thai',
            'bitrate': 128,
          },
          <String, dynamic>{
            'stationuuid': 'th-insecure',
            'name': 'Insecure HTTP Station',
            'url_resolved': 'http://insecure.example.com/radio.mp3',
          },
        ],
      );

      expect(items.length, 1);
      expect(items.first.id, 'rb_th-1');
      expect(items.first.extras?['url'], 'https://stream.example.com/cool.mp3');
      expect(items.first.extras?['isLive'], isTrue);
    });
  });

  group('EvStation & Overpass parser', () {
    test('parses Overpass charging_station nodes and computes distance', () {
      final List<EvStation> parsed =
          PublicEvStationRepository.parseOverpassJson(<String, dynamic>{
        'elements': <dynamic>[
          <String, dynamic>{
            'id': 9001,
            'lat': 13.7466,
            'lon': 100.5393,
            'tags': <String, dynamic>{
              'name': 'Central EV Hub',
              'operator': 'EV Thailand',
              'socket:type2_combo': '2',
              'socket:type2_combo:output': '120 kW',
            },
          },
        ],
      });

      expect(parsed.length, 1);
      expect(parsed.first.name, 'Central EV Hub');
      expect(parsed.first.isFastCharger, isTrue);
      expect(parsed.first.connectors, contains('CCS2'));

      final EvStation withDist = parsed.first.withDistanceFrom(13.7563, 100.5018);
      expect(withDist.distanceKm, isNotNull);
      expect(withDist.distanceKm!, greaterThan(3.0));
      expect(withDist.distanceKm!, lessThan(6.0));
    });
  });

  group('DrivingStateService safety gate', () {
    test('is fail-closed when telemetry is unknown or missing', () {
      expect(
        DrivingStateService.evaluateState(speedKmh: null),
        DrivingSafetyState.unknown,
      );
      expect(
        DrivingStateService.evaluateState(speedKmh: -1.0),
        DrivingSafetyState.unknown,
      );
    });

    test('locks video when moving and unlocks only when confirmed parked', () {
      expect(
        DrivingStateService.evaluateState(speedKmh: 0.0),
        DrivingSafetyState.parked,
      );
      expect(
        DrivingStateService.evaluateState(speedKmh: 2.5),
        DrivingSafetyState.parked,
      );
      expect(
        DrivingStateService.evaluateState(speedKmh: 3.0),
        DrivingSafetyState.moving,
      );
      expect(
        DrivingStateService.evaluateState(speedKmh: 0.0, nativeIsParked: false),
        DrivingSafetyState.moving,
      );
      expect(
        DrivingStateService.evaluateState(speedKmh: 20.0, nativeIsParked: true),
        DrivingSafetyState.parked,
      );
    });
  });
}
