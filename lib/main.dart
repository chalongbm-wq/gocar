import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/launcher_config.dart';
import 'models/media_catalog.dart';
import 'services/carplay_bridge.dart';
import 'services/driving_state_service.dart';
import 'services/ev_station_repository.dart';
import 'services/gocar_audio_handler.dart';
import 'services/radio_repository.dart';
import 'services/unified_media_controller.dart';
import 'services/user_media_store.dart';
import 'ui/home_screen.dart';

late final UserMediaStore _userStore;
late final RadioBrowserRepository _radioRepository;
late final PublicEvStationRepository _evRepository;
late final DrivingStateService _drivingStateService;
late final GoCarAudioHandler _audioHandler;
late final UnifiedMediaController _unifiedMediaController;
late final CarPlayBridge _carPlayBridge;
late final LauncherConfigStore _launcherConfigStore;
late final ValueNotifier<ThemeMode> _themeModeNotifier;

const String _themePrefsKey = 'gocar_theme_mode_v1';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final String savedTheme = prefs.getString(_themePrefsKey) ?? 'light';
  _themeModeNotifier = ValueNotifier<ThemeMode>(
    savedTheme == 'dark' ? ThemeMode.dark : ThemeMode.light,
  );
  _themeModeNotifier.addListener(() {
    prefs.setString(
      _themePrefsKey,
      _themeModeNotifier.value == ThemeMode.dark ? 'dark' : 'light',
    );
  });

  _userStore = UserMediaStore();
  await _userStore.load(prefs);
  GoCarCatalog.attachUserStore(_userStore);

  _radioRepository = RadioBrowserRepository();
  _evRepository = PublicEvStationRepository();
  _drivingStateService = DrivingStateService();
  await _drivingStateService.initialize(prefs);
  _launcherConfigStore = LauncherConfigStore();
  await _launcherConfigStore.load(prefs);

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

  _unifiedMediaController = UnifiedMediaController(audioHandler: _audioHandler);
  _carPlayBridge = CarPlayBridge(_audioHandler)..initialize();

  _userStore.onChanged = () {
    _carPlayBridge.notifyCatalogUpdated();
  };

  unawaited(
    _audioHandler.refreshLiveStations().then((_) {
      _carPlayBridge.notifyCatalogUpdated();
    }),
  );

  runApp(
    GoCarApp(
      audioHandler: _audioHandler,
      unifiedMediaController: _unifiedMediaController,
      carPlayBridge: _carPlayBridge,
      userStore: _userStore,
      evRepository: _evRepository,
      drivingStateService: _drivingStateService,
      launcherConfigStore: _launcherConfigStore,
      themeModeNotifier: _themeModeNotifier,
    ),
  );
}

class GoCarApp extends StatelessWidget {
  const GoCarApp({
    super.key,
    required this.audioHandler,
    required this.unifiedMediaController,
    required this.carPlayBridge,
    required this.userStore,
    required this.evRepository,
    required this.drivingStateService,
    required this.launcherConfigStore,
    required this.themeModeNotifier,
  });

  final GoCarAudioHandler audioHandler;
  final UnifiedMediaController unifiedMediaController;
  final CarPlayBridge carPlayBridge;
  final UserMediaStore userStore;
  final EvStationDataSource evRepository;
  final DrivingStateService drivingStateService;
  final LauncherConfigStore launcherConfigStore;
  final ValueNotifier<ThemeMode> themeModeNotifier;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (_, ThemeMode mode, __) {
        return MaterialApp(
          title: 'GoCar',
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: Colors.white,
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF16A34A),
              secondary: Color(0xFF0284C7),
              surface: Color(0xFFF8FAFC),
            ),
            cardTheme: CardThemeData(
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFFE5E7EB)),
              ),
            ),
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.white,
              foregroundColor: Color(0xFF0F172A),
              elevation: 0,
              surfaceTintColor: Colors.transparent,
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF070B14),
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF38BDF8),
              secondary: Color(0xFF34D399),
              surface: Color(0xFF11192B),
            ),
            cardTheme: CardThemeData(
              color: const Color(0xFF11192B),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFF1E293B)),
              ),
            ),
            appBarTheme: const AppBarTheme(
              backgroundColor: Color(0xFF0B1120),
              elevation: 0,
              surfaceTintColor: Colors.transparent,
            ),
          ),
          home: HomeScreen(
            audioHandler: audioHandler,
            unifiedMediaController: unifiedMediaController,
            carPlayBridge: carPlayBridge,
            userStore: userStore,
            evRepository: evRepository,
            drivingStateService: drivingStateService,
            launcherConfigStore: launcherConfigStore,
            themeModeNotifier: themeModeNotifier,
          ),
        );
      },
    );
  }
}
