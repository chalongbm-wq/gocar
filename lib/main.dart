import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import 'models/media_catalog.dart';
import 'services/carplay_bridge.dart';
import 'services/driving_state_service.dart';
import 'services/ev_station_repository.dart';
import 'services/gocar_audio_handler.dart';
import 'services/radio_repository.dart';
import 'services/user_media_store.dart';
import 'ui/home_screen.dart';

late final UserMediaStore _userStore;
late final RadioBrowserRepository _radioRepository;
late final PublicEvStationRepository _evRepository;
late final DrivingStateService _drivingStateService;
late final GoCarAudioHandler _audioHandler;
late final CarPlayBridge _carPlayBridge;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  _userStore = UserMediaStore();
  await _userStore.load();
  GoCarCatalog.attachUserStore(_userStore);

  _radioRepository = RadioBrowserRepository();
  _evRepository = PublicEvStationRepository();
  _drivingStateService = DrivingStateService();
  await _drivingStateService.initialize();

  _audioHandler = await AudioService.init<GoCarAudioHandler>(
    builder: () => GoCarAudioHandler(
      userStore: _userStore,
      radioRepository: _radioRepository,
    ),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.gocar.app.channel.audio',
      androidNotificationChannelName: 'GoCar Audio Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      fastForwardInterval: Duration(seconds: 10),
      rewindInterval: Duration(seconds: 10),
    ),
  );

  _carPlayBridge = CarPlayBridge(_audioHandler)..initialize();

  // Keep Apple CarPlay tabs automatically synced whenever Favorites/Recents change.
  _userStore.onChanged = () {
    _carPlayBridge.notifyCatalogUpdated();
  };

  // Load live Thai radio stations from Radio Browser API in the background.
  unawaited(
    _audioHandler.refreshLiveStations().then((_) {
      _carPlayBridge.notifyCatalogUpdated();
    }),
  );

  runApp(
    GoCarApp(
      audioHandler: _audioHandler,
      carPlayBridge: _carPlayBridge,
      userStore: _userStore,
      evRepository: _evRepository,
      drivingStateService: _drivingStateService,
    ),
  );
}

class GoCarApp extends StatelessWidget {
  const GoCarApp({
    super.key,
    required this.audioHandler,
    required this.carPlayBridge,
    required this.userStore,
    required this.evRepository,
    required this.drivingStateService,
  });

  final GoCarAudioHandler audioHandler;
  final CarPlayBridge carPlayBridge;
  final UserMediaStore userStore;
  final EvStationDataSource evRepository;
  final DrivingStateService drivingStateService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GoCar',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B1120),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8),
          surface: Color(0xFF161E2E),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0F172A),
          elevation: 0,
        ),
      ),
      home: HomeScreen(
        audioHandler: audioHandler,
        carPlayBridge: carPlayBridge,
        userStore: userStore,
        evRepository: evRepository,
        drivingStateService: drivingStateService,
      ),
    );
  }
}
