import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gocar/models/ev_station.dart';
import 'package:gocar/models/launcher_config.dart';
import 'package:gocar/models/media_catalog.dart';
import 'package:gocar/models/thai_car_catalog.dart';
import 'package:gocar/services/driving_state_service.dart';
import 'package:gocar/services/ev_station_repository.dart';
import 'package:gocar/services/place_search_service.dart';
import 'package:gocar/services/radio_repository.dart';
import 'package:gocar/services/route_service.dart';
import 'package:gocar/services/unified_media_controller.dart';
import 'package:gocar/services/user_media_store.dart';
import 'package:gocar/services/weather_service.dart';
import 'package:gocar/ui/car_browser_screen.dart';
import 'package:gocar/ui/parked_media_screen.dart';
import 'package:gocar/ui/widgets/animated_launcher_subject.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
          <String, dynamic>{
            'type': 'way',
            'id': 9002,
            'center': <String, dynamic>{'lat': 13.7886, 'lon': 100.6745},
            'tags': <String, dynamic>{
              'name': 'PTT Way Polygon Station',
              'operator': 'PTT PluZ',
            },
          },
        ],
      });

      expect(parsed.length, 2);
      expect(parsed.first.name, 'Central EV Hub');
      expect(parsed[1].name, 'PTT Way Polygon Station');
      expect(parsed.first.isFastCharger, isTrue);
      expect(parsed.first.connectors, contains('CCS2'));

      final EvStation withDist = parsed.first.withDistanceFrom(13.7563, 100.5018);
      expect(withDist.distanceKm, isNotNull);
      expect(withDist.distanceKm!, greaterThan(3.0));
      expect(withDist.distanceKm!, lessThan(6.0));
    });
  });

  group('DrivingStateService safety gate & Driver/Passenger roles', () {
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

    test('cuts video to audio-only at custom speed threshold in Driver mode', () {
      expect(
        DrivingStateService.evaluateState(speedKmh: 0.0, speedCutoffKmh: 15.0),
        DrivingSafetyState.parked,
      );
      expect(
        DrivingStateService.evaluateState(speedKmh: 14.9, speedCutoffKmh: 15.0),
        DrivingSafetyState.parked,
      );
      expect(
        DrivingStateService.evaluateState(speedKmh: 15.0, speedCutoffKmh: 15.0),
        DrivingSafetyState.moving,
      );

      const DrivingTelemetry driverStopped = DrivingTelemetry(
        state: DrivingSafetyState.parked,
        speedKmh: 0.0,
        speedCutoffKmh: 15.0,
        role: UserCarRole.driver,
        source: 'gps',
      );
      expect(driverStopped.shouldShowVideo, isTrue);
      expect(driverStopped.isAudioOnlyCutoff, isFalse);

      const DrivingTelemetry driverMoving = DrivingTelemetry(
        state: DrivingSafetyState.moving,
        speedKmh: 40.0,
        speedCutoffKmh: 15.0,
        role: UserCarRole.driver,
        source: 'gps',
      );
      expect(driverMoving.shouldShowVideo, isFalse);
      expect(driverMoving.isAudioOnlyCutoff, isTrue);
    });

    test('keeps video visible in Passenger mode and persists settings', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final DrivingStateService service = DrivingStateService();
      await service.initialize();

      await service.setSpeedCutoffKmh(20.0);
      service.setDebugSpeedKmh(25.0);
      expect(service.telemetry.value.role, UserCarRole.driver);
      expect(service.telemetry.value.shouldShowVideo, isFalse);
      expect(service.telemetry.value.isAudioOnlyCutoff, isTrue);

      await service.setRole(UserCarRole.passenger);
      expect(service.telemetry.value.role, UserCarRole.passenger);
      expect(service.telemetry.value.shouldShowVideo, isTrue);
      expect(service.telemetry.value.isAudioOnlyCutoff, isFalse);
      expect(service.videoAllowed.value, isTrue);

      // Ensure continuous speed ticks in Passenger mode do NOT trigger videoAllowed rebuilds.
      int videoAllowedNotifications = 0;
      service.videoAllowed.addListener(() => videoAllowedNotifications++);
      service.setDebugSpeedKmh(40.0);
      service.setDebugSpeedKmh(65.0);
      service.setDebugSpeedKmh(90.0);
      expect(videoAllowedNotifications, 0);

      // Verify persistence in a fresh instance.
      final DrivingStateService reloaded = DrivingStateService();
      await reloaded.initialize();
      expect(reloaded.telemetry.value.role, UserCarRole.passenger);
      expect(reloaded.telemetry.value.speedCutoffKmh, 20.0);
      service.dispose();
      reloaded.dispose();
    });
  });

  group('CarBrowserScreen URL normalizer', () {
    test('normalizes bare domains to HTTPS and plain text to Google search', () {
      expect(
        CarBrowserScreen.normalizeInputToUri('google.com').toString(),
        'https://google.com',
      );
      expect(
        CarBrowserScreen.normalizeInputToUri('https://m.youtube.com').toString(),
        'https://m.youtube.com',
      );
      expect(
        CarBrowserScreen.normalizeInputToUri('สถานีชาร์จ EV ใกล้ฉัน').toString(),
        contains('https://www.google.com/search?q='),
      );
      expect(
        CarBrowserScreen.isGoogleAuthUrl('https://accounts.google.com/signin'),
        isTrue,
      );
      expect(
        CarBrowserScreen.isGoogleAuthUrl('https://mail.google.com/mail'),
        isTrue,
      );
      expect(
        CarBrowserScreen.isGoogleAuthUrl('https://m.youtube.com'),
        isFalse,
      );
      expect(
        CarBrowserScreen.isProcessTerminatedError(
          WebResourceErrorType.webContentProcessTerminated,
        ),
        isTrue,
      );
      expect(
        CarBrowserScreen.isProcessTerminatedError(
          WebResourceErrorType.webViewInvalidated,
        ),
        isTrue,
      );
      expect(
        CarBrowserScreen.isProcessTerminatedError(
          WebResourceErrorType.connect,
        ),
        isFalse,
      );
      expect(CarBrowserScreen.isBlankDomProbeResult(null), isTrue);
      expect(CarBrowserScreen.isBlankDomProbeResult('"about:blank|0"'), isTrue);
      expect(
        CarBrowserScreen.isBlankDomProbeResult('"https://m.youtube.com/|0"'),
        isTrue,
      );
      expect(
        CarBrowserScreen.isBlankDomProbeResult('"https://m.youtube.com/|14"'),
        isFalse,
      );
    });
  });

  group('OsrmRouteService parser', () {
    test('parses OSRM GeoJSON coordinates and Thai turn instructions', () {
      final DrivingRoute? route = OsrmRouteService.parseRouteJson(
        <String, dynamic>{
          'routes': <dynamic>[
            <String, dynamic>{
              'distance': 4200.0,
              'duration': 540.0,
              'geometry': <String, dynamic>{
                'coordinates': <dynamic>[
                  <double>[100.5018, 13.7563],
                  <double>[100.5200, 13.7510],
                  <double>[100.5393, 13.7466],
                ],
              },
              'legs': <dynamic>[
                <String, dynamic>{
                  'steps': <dynamic>[
                    <String, dynamic>{
                      'name': 'ถ.ราชดำริ',
                      'distance': 850.0,
                      'maneuver': <String, dynamic>{
                        'type': 'turn',
                        'modifier': 'left',
                      },
                    },
                  ],
                },
              ],
            },
          ],
        },
      );

      expect(route, isNotNull);
      expect(route!.points.length, 3);
      expect(route.durationMinutes, 9);
      expect(route.steps.first.instruction, contains('เลี้ยวซ้าย'));
      expect(route.steps.first.instruction, contains('ถ.ราชดำริ'));
    });
  });

  group('EV Brand Filter & Area Search', () {
    test('matches Thai EV brands and detects brand queries', () {
      final EvStation ptt = PublicEvStationRepository.fallbackThailandStations
          .firstWhere((EvStation s) => s.id == 'ev_th_ptt_vibhavadi');
      final EvStation pea = PublicEvStationRepository.fallbackThailandStations
          .firstWhere((EvStation s) => s.id == 'ev_th_pea_volta_rama9');

      expect(PublicEvStationRepository.matchesBrand(ptt, 'ptt'), isTrue);
      expect(PublicEvStationRepository.matchesBrand(ptt, 'pea'), isFalse);
      expect(PublicEvStationRepository.matchesBrand(pea, 'pea'), isTrue);
      expect(PublicEvStationRepository.detectBrandKeyFromQuery('PEA VOLTA'), 'pea');
      expect(PublicEvStationRepository.detectBrandKeyFromQuery('PTT'), 'ptt');
    });

    test('parses Nominatim place search JSON results', () {
      final List<PlaceSearchResult> places =
          NominatimPlaceSearchService.parseJsonList(<dynamic>[
        <String, dynamic>{
          'name': 'เมืองพัทยา',
          'display_name': 'เมืองพัทยา, จังหวัดชลบุรี, ประเทศไทย',
          'lat': '12.9366924',
          'lon': '100.8865002',
        },
      ]);

      expect(places.length, 1);
      expect(places.first.name, 'เมืองพัทยา');
      expect(places.first.latitude, closeTo(12.936, 0.01));
    });
  });

  group('ParkedMediaScreen local video helpers', () {
    test('formats durations, titles, and resolutions cleanly', () {
      expect(
        ParkedMediaScreen.formatDuration(const Duration(seconds: 65)),
        '01:05',
      );
      expect(
        ParkedMediaScreen.formatDuration(
          const Duration(hours: 1, minutes: 5, seconds: 9),
        ),
        '1:05:09',
      );
      expect(
        ParkedMediaScreen.cleanVideoTitle('IMG_1234.MOV', 0),
        'IMG_1234',
      );
      expect(
        ParkedMediaScreen.cleanVideoTitle('   ', 2),
        'วิดีโอในเครื่อง #3',
      );
      expect(ParkedMediaScreen.resolutionLabel(3840, 2160), '4K');
      expect(ParkedMediaScreen.resolutionLabel(1080, 1920), '1080p');
      expect(ParkedMediaScreen.resolutionLabel(1280, 720), '720p');
      expect(ParkedMediaScreen.resolutionLabel(0, 0), isNull);
    });
  });

  group('GoCar 3D Launcher config & Weather parser', () {
    test('persists Launcher character, car model, paint color, glow and backdrop', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final LauncherConfigStore store = LauncherConfigStore();
      await store.load();

      // Default must be Chery Q in Creamy Beige!
      expect(store.config.value.carModel.id, 'chery_q');
      expect(store.config.value.carModel.brand, 'Chery');
      expect(store.config.value.carModel.bodyStyle, CarBodyStyle.cheryQ);
      expect(store.config.value.carColorValue, 0xFFDDD4C1);

      // Verify Thailand all-brands catalog search
      expect(ThaiCarCatalog.brands.length, greaterThanOrEqualTo(20));
      expect(
        ThaiCarCatalog.search(query: 'byd').any((m) => m.id == 'byd_dolphin'),
        isTrue,
      );
      expect(
        ThaiCarCatalog.search(brand: 'Toyota')
            .any((m) => m.id == 'toyota_hilux_revo'),
        isTrue,
      );

      await store.update(
        const LauncherConfig(
          character: LauncherCharacter.car,
          carModelId: 'byd_seal',
          backdrop: LauncherBackdrop.auroraNight,
          carColorValue: 0xFFDC2626,
          glowColorValue: 0xFF38BDF8,
          showWeather: true,
          showTripStats: false,
        ),
      );

      final LauncherConfigStore reloaded = LauncherConfigStore();
      await reloaded.load();
      expect(reloaded.config.value.carModelId, 'byd_seal');
      expect(reloaded.config.value.carModel.brand, 'BYD');
      expect(reloaded.config.value.backdrop, LauncherBackdrop.auroraNight);
      expect(reloaded.config.value.carColorValue, 0xFFDC2626);
      expect(reloaded.config.value.showTripStats, isFalse);
      store.dispose();
      reloaded.dispose();
    });

    test('parses Open-Meteo temperature, rain probability and PM2.5', () {
      final WeatherSnapshot snap = OpenMeteoWeatherService.parsePayloads(
        weatherJson: <String, dynamic>{
          'current': <String, dynamic>{
            'temperature_2m': 24.5,
            'weather_code': 2,
            'precipitation_probability': 15,
          },
        },
        airJson: <String, dynamic>{
          'current': <String, dynamic>{'pm2_5': 20.4},
        },
      );

      expect(snap.temperatureC, closeTo(24.5, 0.01));
      expect(snap.rainChancePercent, 15);
      expect(snap.pm25, closeTo(20.4, 0.01));
      expect(snap.conditionLabel, 'มีเมฆบางส่วน');
    });

    test('animates front and back pet legs in opposite stride while keeping face crisp', () {
      // Parked: legs stay still
      final Offset parkedFront = RunningPetMeshPainter.computeVertexOffset(
        u: 0.72,
        v: 0.90,
        speedKmh: 0.0,
        motionPhase: 1.0,
        ambientPhase: 0.25,
      );
      expect(parkedFront, Offset.zero);

      // Driving at 50 km/h: front & hind legs swing in opposite horizontal directions
      final Offset movingFront = RunningPetMeshPainter.computeVertexOffset(
        u: 0.72,
        v: 0.90,
        speedKmh: 50.0,
        motionPhase: 0.8,
        ambientPhase: 0.25,
      );
      final Offset movingBack = RunningPetMeshPainter.computeVertexOffset(
        u: 0.28,
        v: 0.90,
        speedKmh: 50.0,
        motionPhase: 0.8,
        ambientPhase: 0.25,
      );
      expect(movingFront.dx * movingBack.dx, lessThan(0));

      // Face center remains completely undistorted
      final Offset faceCenter = RunningPetMeshPainter.computeVertexOffset(
        u: 0.65,
        v: 0.38,
        speedKmh: 50.0,
        motionPhase: 0.8,
        ambientPhase: 0.25,
      );
      expect(faceCenter, Offset.zero);

      // Every CarBodyStyle has valid normalized wheel rigs
      for (final CarBodyStyle style in CarBodyStyle.values) {
        final CarWheelRig rig = CarWheelRig.forStyle(style);
        expect(rig.rear.cx, inInclusiveRange(0.02, 0.40));
        expect(rig.front.cx, inInclusiveRange(0.40, 0.92));
      }
    });

    test('UnifiedMediaController dispatches play/prev/next to active Browser or Video source', () async {
      final UnifiedMediaController ctrl = UnifiedMediaController();
      final List<String> log = <String>[];

      ctrl.registerBrowserActions(
        MediaSourceActions(
          togglePlayPause: () async => log.add('browser_toggle'),
          skipNext: () async => log.add('browser_next'),
          skipPrevious: () async => log.add('browser_prev'),
        ),
      );
      ctrl.registerLocalVideoActions(
        MediaSourceActions(
          togglePlayPause: () async => log.add('video_toggle'),
          skipNext: () async => log.add('video_next'),
          skipPrevious: () async => log.add('video_prev'),
        ),
      );

      ctrl.reportBrowserMediaState(
        title: 'Oriental R&B',
        subtitle: 'youtube.com',
        isPlaying: true,
      );
      expect(ctrl.state.value.source, ActiveMediaSource.browser);
      await ctrl.togglePlayPause();
      await ctrl.skipNext();
      await ctrl.skipPrevious();

      ctrl.reportLocalVideoState(
        title: 'Trip_Clip',
        subtitle: 'วิดีโอในเครื่อง',
        isPlaying: true,
      );
      expect(ctrl.state.value.source, ActiveMediaSource.localVideo);
      await ctrl.togglePlayPause();
      await ctrl.skipNext();
      await ctrl.skipPrevious();

      expect(log, <String>[
        'browser_toggle',
        'browser_next',
        'browser_prev',
        'video_toggle',
        'video_next',
        'video_prev',
      ]);
      ctrl.dispose();
    });
  });
}
