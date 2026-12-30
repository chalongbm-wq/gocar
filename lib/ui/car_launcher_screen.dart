import 'dart:async';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/launcher_config.dart';
import '../models/thai_car_catalog.dart';
import '../services/driving_state_service.dart';
import '../services/gocar_audio_handler.dart';
import '../services/weather_service.dart';
import 'widgets/launcher_stage_painter.dart';

/// Customizable 3D Car Launcher Dashboard inspired by modern car cockpit launchers:
/// - Day City skyline / Night Aurora Borealis / Sunset / Cyber Neon backdrops
/// - Tilted 3D perspective compass ring rotating with GPS heading
/// - 4 selectable Cars (spinning alloy wheels, custom metallic paint, headlights)
/// - 4 adorable Animated Animals (Shiba Inu, Orange Cat, Panda, Bunny) that blink,
///   wag ears/tail, and run/hop faster as driving speed increases
/// - Live Clock, Open-Meteo Weather + PM2.5, Live Speedometer + Trip Computer
/// - Integrated Media Dock + 1-tap shortcuts to Radio, YouTube, Telegram, Video, EV Map
class CarLauncherScreen extends StatefulWidget {
  const CarLauncherScreen({
    super.key,
    required this.configStore,
    required this.drivingStateService,
    required this.audioHandler,
    required this.themeModeNotifier,
    required this.onOpenRadioSheet,
    required this.onOpenBrowserUrl,
    required this.onSwitchTab,
    this.isActive = true,
  });

  final LauncherConfigStore configStore;
  final DrivingStateService drivingStateService;
  final GoCarAudioHandler audioHandler;
  final ValueNotifier<ThemeMode> themeModeNotifier;
  final VoidCallback onOpenRadioSheet;
  final ValueChanged<String> onOpenBrowserUrl;
  final ValueChanged<int> onSwitchTab;
  final bool isActive;

  @override
  State<CarLauncherScreen> createState() => _CarLauncherScreenState();
}

class _CarLauncherScreenState extends State<CarLauncherScreen>
    with TickerProviderStateMixin {
  final OpenMeteoWeatherService _weatherService = OpenMeteoWeatherService();

  late final AnimationController _ambientController;
  late final AnimationController _tapBounceController;
  late final Ticker _motionTicker;

  Duration _lastTick = Duration.zero;
  double _wheelPhase = 0.0;
  double _demoHeading = 0.0;

  // Local visual-only "Test Drive" speed preview so users can watch their car/pet
  // animate indoors without affecting DrivingStateService's real safety gate.
  bool _testDrivePreview = false;
  double _testDriveSpeedKmh = 48.0;

  DateTime _now = DateTime.now();
  Timer? _clockTimer;
  WeatherSnapshot _weather = OpenMeteoWeatherService.fallbackSnapshot;
  bool _loadingWeather = false;

  @override
  void initState() {
    super.initState();
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
    _tapBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _motionTicker = createTicker(_onMotionTick);

    if (widget.isActive) {
      _startAnimations();
    }

    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
    _refreshWeather();
  }

  @override
  void didUpdateWidget(covariant CarLauncherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _startAnimations();
    } else if (!widget.isActive && oldWidget.isActive) {
      _stopAnimations();
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _motionTicker.dispose();
    _ambientController.dispose();
    _tapBounceController.dispose();
    super.dispose();
  }

  void _startAnimations() {
    if (!_ambientController.isAnimating) {
      _ambientController.repeat();
    }
    if (!_motionTicker.isActive) {
      _lastTick = Duration.zero;
      _motionTicker.start();
    }
  }

  void _stopAnimations() {
    _ambientController.stop();
    if (_motionTicker.isActive) {
      _motionTicker.stop();
    }
  }

  void _onMotionTick(Duration elapsed) {
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final double dt =
        ((elapsed - _lastTick).inMicroseconds / 1000000.0).clamp(0.0, 0.05);
    _lastTick = elapsed;

    final double liveSpeed = widget.drivingStateService.telemetry.value.speedKmh;
    final double effectiveSpeed =
        _testDrivePreview ? _testDriveSpeedKmh : liveSpeed;

    if (effectiveSpeed >= 1.5) {
      _wheelPhase = (_wheelPhase + dt * (effectiveSpeed * 0.22)) % (math.pi * 200);
      if (_testDrivePreview) {
        _demoHeading = (_demoHeading + dt * 16.0) % 360.0;
      }
    }
  }

  Future<void> _refreshWeather({bool force = false}) async {
    if (_loadingWeather) return;
    setState(() => _loadingWeather = true);
    final DrivingTelemetry t = widget.drivingStateService.telemetry.value;
    final double lat = t.latitude ?? 13.7563;
    final double lon = t.longitude ?? 100.5018;
    final WeatherSnapshot next = await _weatherService.fetchWeather(
      latitude: lat,
      longitude: lon,
      forceRefresh: force,
    );
    if (!mounted) return;
    setState(() {
      _weather = next;
      _loadingWeather = false;
    });
  }

  bool _isBackdropDark(LauncherConfig cfg, bool appIsDark) {
    switch (cfg.backdrop) {
      case LauncherBackdrop.cityDay:
        return false;
      case LauncherBackdrop.auroraNight:
      case LauncherBackdrop.sunsetDrive:
      case LauncherBackdrop.cyberNeon:
        return true;
      case LauncherBackdrop.autoDayNight:
        return appIsDark;
    }
  }

  void _triggerMascotTap() {
    _tapBounceController.forward(from: 0.0);
  }

  String _formatClock(DateTime dt) {
    final String hh = dt.hour.toString().padLeft(2, '0');
    final String mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _formatDate(DateTime dt) {
    const List<String> days = <String>[
      'จันทร์',
      'อังคาร',
      'พุธ',
      'พฤหัสบดี',
      'ศุกร์',
      'เสาร์',
      'อาทิตย์',
    ];
    const List<String> months = <String>[
      'มกราคม',
      'กุมภาพันธ์',
      'มีนาคม',
      'เมษายน',
      'พฤษภาคม',
      'มิถุนายน',
      'กรกฎาคม',
      'สิงหาคม',
      'กันยายน',
      'ตุลาคม',
      'พฤศจิกายน',
      'ธันวาคม',
    ];
    return 'วัน${days[dt.weekday - 1]} ${dt.day} ${months[dt.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final bool appIsDark = Theme.of(context).brightness == Brightness.dark;

    return ValueListenableBuilder<LauncherConfig>(
      valueListenable: widget.configStore.config,
      builder: (BuildContext context, LauncherConfig cfg, _) {
        final bool darkSurface = _isBackdropDark(cfg, appIsDark);
        final Color fgPrimary =
            darkSurface ? Colors.white : const Color(0xFF0F172A);
        final Color fgMuted =
            darkSurface ? Colors.white70 : const Color(0xFF475569);

        return ValueListenableBuilder<DrivingTelemetry>(
          valueListenable: widget.drivingStateService.telemetry,
          builder: (BuildContext context, DrivingTelemetry telemetry, _) {
            final double displaySpeed =
                _testDrivePreview ? _testDriveSpeedKmh : telemetry.speedKmh;
            final double displayHeading =
                _testDrivePreview ? _demoHeading : telemetry.headingDegrees;

            return LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool isLandscape =
                    constraints.maxWidth > constraints.maxHeight;

                return Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    // 1. Dynamic Sky Backdrop (City Day / Aurora Night / Sunset / Neon)
                    RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _ambientController,
                        builder: (_, __) => CustomPaint(
                          painter: LauncherBackdropPainter(
                            backdrop: cfg.backdrop,
                            isDarkTheme: appIsDark,
                            ambientPhase: _ambientController.value,
                            glowColor: cfg.glowColor,
                            speedKmh: displaySpeed,
                          ),
                        ),
                      ),
                    ),

                    // 2. Main Dashboard Content
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isLandscape ? 20 : 16,
                        isLandscape ? 12 : 14,
                        isLandscape ? 20 : 16,
                        isLandscape ? 12 : 86,
                      ),
                      child: Column(
                        children: <Widget>[
                          // Top HUD: Clock + Weather (Left) | Speedometer + Trip (Right)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: _buildClockAndWeather(
                                  cfg: cfg,
                                  fgPrimary: fgPrimary,
                                  fgMuted: fgMuted,
                                  compact: !isLandscape,
                                ),
                              ),
                              _buildSpeedAndTrip(
                                cfg: cfg,
                                telemetry: telemetry,
                                displaySpeed: displaySpeed,
                                fgPrimary: fgPrimary,
                                fgMuted: fgMuted,
                                compact: !isLandscape,
                              ),
                            ],
                          ),

                          // Center 3D Compass + Animated Car/Pet Stage
                          Expanded(
                            child: Stack(
                              alignment: Alignment.center,
                              children: <Widget>[
                                GestureDetector(
                                  onTap: _triggerMascotTap,
                                  behavior: HitTestBehavior.opaque,
                                  child: RepaintBoundary(
                                    child: AnimatedBuilder(
                                      animation: Listenable.merge(<Listenable>[
                                        _ambientController,
                                        _tapBounceController,
                                      ]),
                                      builder: (_, __) {
                                        final double bounce = math.sin(
                                          _tapBounceController.value * math.pi,
                                        );
                                        return SizedBox.expand(
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: <Widget>[
                                              Positioned.fill(
                                                child: CustomPaint(
                                                  painter: CompassRing3DPainter(
                                                    headingDegrees:
                                                        displayHeading,
                                                    isDarkSurface: darkSurface,
                                                    glowColor: cfg.glowColor,
                                                    speedKmh: displaySpeed,
                                                    motionPhase:
                                                        _ambientController.value,
                                                  ),
                                                ),
                                              ),
                                              FractionallySizedBox(
                                                widthFactor:
                                                    isLandscape ? 0.50 : 0.84,
                                                heightFactor:
                                                    isLandscape ? 0.88 : 0.72,
                                                child: CustomPaint(
                                                  painter:
                                                      LauncherCharacterPainter(
                                                    character: cfg.character,
                                                    carModel: cfg.carModel,
                                                    carColor: cfg.carColor,
                                                    glowColor: cfg.glowColor,
                                                    isDarkSurface: darkSurface,
                                                    speedKmh: displaySpeed,
                                                    wheelPhase: _wheelPhase,
                                                    ambientPhase:
                                                        _ambientController.value,
                                                    tapBounce: bounce,
                                                  ),
                                                ),
                                              ),
                                              // Subtle brand/model badge pill centered below stage
                                              Positioned(
                                                bottom: 10,
                                                child: InkWell(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                  onTap: _openCustomizerSheet,
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: darkSurface
                                                          ? Colors.black
                                                              .withValues(
                                                                alpha: 0.48,
                                                              )
                                                          : Colors.white
                                                              .withValues(
                                                                alpha: 0.72,
                                                              ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            14,
                                                          ),
                                                      border: Border.all(
                                                        color: darkSurface
                                                            ? cfg.glowColor
                                                                .withValues(
                                                                  alpha: 0.45,
                                                                )
                                                            : Colors.black12,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: <Widget>[
                                                        Text(
                                                          cfg.character.isVehicle
                                                              ? cfg.carModel
                                                                  .fullName
                                                              : cfg.character
                                                                  .displayName,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: fgPrimary,
                                                          ),
                                                        ),
                                                        if (cfg.character
                                                            .isVehicle) ...<Widget>[
                                                          const SizedBox(
                                                            width: 5,
                                                          ),
                                                          Container(
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              horizontal: 5,
                                                              vertical: 1,
                                                            ),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: ThaiCarCatalog
                                                                  .powertrainColor(
                                                                    cfg.carModel
                                                                        .powertrain,
                                                                  )
                                                                  .withValues(
                                                                    alpha: 0.18,
                                                                  ),
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                        6,
                                                                      ),
                                                            ),
                                                            child: Text(
                                                              cfg.carModel
                                                                  .powertrain,
                                                              style: TextStyle(
                                                                fontSize: 9,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color: ThaiCarCatalog
                                                                    .powertrainColor(
                                                                      cfg.carModel
                                                                          .powertrain,
                                                                    ),
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),

                                // Stage bottom-left quick buttons (Customize + Reset Trip)
                                Positioned(
                                  left: 0,
                                  bottom: 6,
                                  child: Row(
                                    children: <Widget>[
                                      _StageMiniButton(
                                        icon: Icons.tune_rounded,
                                        tooltip: 'ปรับแต่งรถ / สัตว์ / ฉาก',
                                        darkSurface: darkSurface,
                                        accent: cfg.glowColor,
                                        highlighted: true,
                                        onTap: _openCustomizerSheet,
                                      ),
                                      const SizedBox(width: 8),
                                      _StageMiniButton(
                                        icon: Icons.restart_alt_rounded,
                                        tooltip: 'รีเซ็ตระยะทางทริป',
                                        darkSurface: darkSurface,
                                        accent: cfg.glowColor,
                                        onTap: () {
                                          widget.drivingStateService
                                              .resetTrip();
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content:
                                                  Text('รีเซ็ตสถิติทริปแล้ว'),
                                              duration: Duration(seconds: 2),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),

                                // Stage bottom-right quick buttons (Test Drive + Day/Night)
                                Positioned(
                                  right: 0,
                                  bottom: 6,
                                  child: Row(
                                    children: <Widget>[
                                      _StageMiniButton(
                                        icon: _testDrivePreview
                                            ? Icons.stop_rounded
                                            : Icons.speed_rounded,
                                        label: _testDrivePreview
                                            ? 'หยุดทดลอง'
                                            : 'ทดลองวิ่ง',
                                        tooltip:
                                            'ทดลองวิ่งดูแอนิเมชันรถ/สัตว์ขยับตัว',
                                        darkSurface: darkSurface,
                                        accent: cfg.glowColor,
                                        highlighted: _testDrivePreview,
                                        onTap: () {
                                          setState(() {
                                            _testDrivePreview =
                                                !_testDrivePreview;
                                          });
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                      _StageMiniButton(
                                        icon: darkSurface
                                            ? Icons.light_mode_rounded
                                            : Icons.dark_mode_rounded,
                                        tooltip: 'สลับกลางวัน / กลางคืน',
                                        darkSurface: darkSurface,
                                        accent: cfg.glowColor,
                                        onTap: () {
                                          final ThemeMode next = appIsDark
                                              ? ThemeMode.light
                                              : ThemeMode.dark;
                                          widget.themeModeNotifier.value = next;
                                          if (cfg.backdrop !=
                                              LauncherBackdrop.autoDayNight) {
                                            widget.configStore.update(
                                              cfg.copyWith(
                                                backdrop: LauncherBackdrop
                                                    .autoDayNight,
                                              ),
                                            );
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 8),

                          // Bottom Launcher Glass Dock (Media + App Shortcuts!)
                          _buildBottomGlassDock(
                            cfg: cfg,
                            darkSurface: darkSurface,
                            isLandscape: isLandscape,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildClockAndWeather({
    required LauncherConfig cfg,
    required Color fgPrimary,
    required Color fgMuted,
    required bool compact,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          _formatClock(_now),
          style: TextStyle(
            fontSize: compact ? 38 : 46,
            height: 1.0,
            fontWeight: FontWeight.w300,
            letterSpacing: -1.5,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            color: fgPrimary,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          _formatDate(_now),
          style: TextStyle(
            fontSize: compact ? 12 : 13,
            fontWeight: FontWeight.w500,
            color: fgMuted,
          ),
        ),
        if (cfg.showWeather) ...<Widget>[
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _refreshWeather(force: true),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(_weather.icon, size: 16, color: Colors.amberAccent),
                    const SizedBox(width: 6),
                    Text(
                      '${_weather.temperatureC.toStringAsFixed(0)}° ${_weather.conditionLabel}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: fgPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.water_drop_outlined,
                      size: 14,
                      color: fgMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_weather.rainChancePercent}% โอกาสฝนตก',
                      style: TextStyle(fontSize: 11, color: fgMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.air_rounded, size: 14, color: _weather.pm25Color),
                    const SizedBox(width: 6),
                    Text(
                      '${_weather.pm25.toStringAsFixed(0)} ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _weather.pm25Color,
                      ),
                    ),
                    Text(
                      'PM 2.5',
                      style: TextStyle(fontSize: 11, color: fgMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSpeedAndTrip({
    required LauncherConfig cfg,
    required DrivingTelemetry telemetry,
    required double displaySpeed,
    required Color fgPrimary,
    required Color fgMuted,
    required bool compact,
  }) {
    final double avgSpeed =
        _testDrivePreview ? 34.0 : telemetry.tripAverageSpeedKmh;
    final int mins = _testDrivePreview ? 8 : telemetry.tripDurationMinutes;
    final double distKm = _testDrivePreview ? 4.2 : telemetry.tripDistanceKm;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          displaySpeed.toStringAsFixed(0),
          style: TextStyle(
            fontSize: compact ? 42 : 52,
            height: 0.95,
            fontWeight: FontWeight.w300,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            color: fgPrimary,
          ),
        ),
        Text(
          _testDrivePreview ? 'km/h (ทดลอง)' : 'km/h',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _testDrivePreview ? cfg.glowColor : fgMuted,
          ),
        ),
        if (cfg.showTripStats) ...<Widget>[
          const SizedBox(height: 10),
          _TripStatRow(
            label: 'avg ${avgSpeed.toStringAsFixed(0)} km/h',
            icon: Icons.speed_rounded,
            fgPrimary: fgPrimary,
            fgMuted: fgMuted,
          ),
          const SizedBox(height: 4),
          _TripStatRow(
            label: '$mins min',
            icon: Icons.timer_outlined,
            fgPrimary: fgPrimary,
            fgMuted: fgMuted,
          ),
          const SizedBox(height: 4),
          _TripStatRow(
            label: '${distKm.toStringAsFixed(1)} km',
            icon: Icons.add_road_rounded,
            fgPrimary: fgPrimary,
            fgMuted: fgMuted,
          ),
        ],
      ],
    );
  }

  Widget _buildBottomGlassDock({
    required LauncherConfig cfg,
    required bool darkSurface,
    required bool isLandscape,
  }) {
    final Color dockBg = darkSurface
        ? const Color(0xCC0D1821)
        : const Color(0xE6FFFFFF);
    final Color dockBorder = darkSurface
        ? cfg.glowColor.withValues(alpha: 0.30)
        : const Color(0xFFD5DDE8);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isLandscape ? 12 : 10,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: dockBg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: dockBorder, width: 1.2),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: darkSurface ? 0.35 : 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          // Left quick-launch app buttons
          _DockAppButton(
            icon: Icons.play_arrow_rounded,
            bgColor: const Color(0xFFFF0000),
            tooltip: 'YouTube',
            onTap: () => widget.onOpenBrowserUrl('https://m.youtube.com'),
          ),
          const SizedBox(width: 8),
          _DockAppButton(
            icon: Icons.send_rounded,
            bgColor: const Color(0xFF229ED9),
            tooltip: 'Telegram',
            onTap: () => widget.onOpenBrowserUrl('https://web.telegram.org'),
          ),
          if (isLandscape) ...<Widget>[
            const SizedBox(width: 8),
            _DockAppButton(
              icon: Icons.ondemand_video_rounded,
              bgColor: const Color(0xFF6366F1),
              tooltip: 'วิดีโอในเครื่อง',
              onTap: () => widget.onSwitchTab(2),
            ),
          ],
          const SizedBox(width: 10),

          // Center Live Media / Radio Controller Pill (matches reference screenshot!)
          Expanded(
            child: _buildDockMediaPill(cfg, darkSurface),
          ),

          const SizedBox(width: 10),
          // Right quick-launch buttons
          _DockAppButton(
            icon: Icons.radio_rounded,
            bgColor: const Color(0xFF16A34A),
            tooltip: 'คลังสถานีวิทยุ GoCar',
            onTap: widget.onOpenRadioSheet,
          ),
          const SizedBox(width: 8),
          _DockAppButton(
            icon: Icons.ev_station_rounded,
            bgColor: const Color(0xFF0284C7),
            tooltip: 'แผนที่จุดชาร์จ EV',
            onTap: () => widget.onSwitchTab(3),
          ),
        ],
      ),
    );
  }

  Widget _buildDockMediaPill(LauncherConfig cfg, bool darkSurface) {
    final Color pillBg = darkSurface
        ? const Color(0xFF091118)
        : const Color(0xFFF1F5F9);
    final Color titleColor =
        darkSurface ? Colors.white : const Color(0xFF0F172A);
    final Color subColor =
        darkSurface ? Colors.white60 : const Color(0xFF64748B);

    return StreamBuilder<MediaItem?>(
      stream: widget.audioHandler.mediaItem,
      builder: (_, AsyncSnapshot<MediaItem?> itemSnap) {
        final MediaItem? item = itemSnap.data;
        return StreamBuilder<PlaybackState>(
          stream: widget.audioHandler.playbackState,
          builder: (_, AsyncSnapshot<PlaybackState> stateSnap) {
            final bool playing = stateSnap.data?.playing ?? false;
            return InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: widget.onOpenRadioSheet,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item?.title ?? 'GoCar Radio',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: titleColor,
                            ),
                          ),
                          Text(
                            item?.artist ?? 'แตะเพื่อเลือกสถานี',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10, color: subColor),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: Icon(
                        Icons.skip_previous_rounded,
                        size: 20,
                        color: titleColor,
                      ),
                      onPressed: widget.audioHandler.skipToPrevious,
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      icon: Icon(
                        playing
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        size: 30,
                        color: darkSurface ? cfg.glowColor : const Color(0xFF0F172A),
                      ),
                      onPressed: () {
                        if (playing) {
                          widget.audioHandler.pause();
                        } else {
                          widget.audioHandler.play();
                        }
                      },
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: Icon(
                        Icons.skip_next_rounded,
                        size: 20,
                        color: titleColor,
                      ),
                      onPressed: widget.audioHandler.skipToNext,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openCustomizerSheet() async {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    String selectedBrand = '';
    String carSearchQuery = '';
    final TextEditingController carSearchCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: isDark ? const Color(0xFF0E1627) : Colors.white,
      builder: (BuildContext ctx) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return ValueListenableBuilder<LauncherConfig>(
              valueListenable: widget.configStore.config,
              builder: (BuildContext context, LauncherConfig cfg, _) {
                final List<ThaiCarModel> filteredModels = ThaiCarCatalog.search(
                  brand: selectedBrand,
                  query: carSearchQuery,
                );

                return DraggableScrollableSheet(
                  expand: false,
                  initialChildSize: 0.84,
                  minChildSize: 0.50,
                  maxChildSize: 0.95,
                  builder: (_, ScrollController scrollController) {
                    return ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            const Icon(
                              Icons.auto_awesome_rounded,
                              color: Color(0xFF10B981),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'ปรับแต่ง GoCar Launcher',
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: () {
                                setState(() {
                                  _testDrivePreview = !_testDrivePreview;
                                });
                                setSheetState(() {});
                              },
                              icon: Icon(
                                _testDrivePreview
                                    ? Icons.stop_rounded
                                    : Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: Text(
                                _testDrivePreview ? 'หยุดทดลอง' : 'ทดลองวิ่ง',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Mode Toggle: All Thailand Cars vs Cute Animated Animals
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<bool>(
                            segments: const <ButtonSegment<bool>>[
                              ButtonSegment<bool>(
                                value: true,
                                icon: Icon(Icons.directions_car_rounded),
                                label: Text('รถยนต์ (ทุกค่ายในไทย)'),
                              ),
                              ButtonSegment<bool>(
                                value: false,
                                icon: Icon(Icons.pets_rounded),
                                label: Text('สัตว์น่ารัก'),
                              ),
                            ],
                            selected: <bool>{cfg.character.isVehicle},
                            onSelectionChanged: (Set<bool> sel) {
                              final bool pickCar = sel.first;
                              widget.configStore.update(
                                cfg.copyWith(
                                  character: pickCar
                                      ? LauncherCharacter.car
                                      : LauncherCharacter.shibaInu,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (cfg.character.isVehicle) ...<Widget>[
                          // Search Car Brand or Model
                          TextField(
                            controller: carSearchCtrl,
                            onChanged: (String v) =>
                                setSheetState(() => carSearchQuery = v),
                            decoration: InputDecoration(
                              hintText:
                                  'ค้นหายี่ห้อ/รุ่นรถ เช่น Chery Q, BYD, Toyota, Honda...',
                              prefixIcon:
                                  const Icon(Icons.search_rounded, size: 20),
                              suffixIcon: carSearchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        carSearchCtrl.clear();
                                        setSheetState(
                                          () => carSearchQuery = '',
                                        );
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF151F33)
                                  : const Color(0xFFF1F5F9),
                              contentPadding:
                                  const EdgeInsets.symmetric(vertical: 0),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(18),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Brand Filter Chips (20+ Thailand Brands)
                          SizedBox(
                            height: 38,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: <Widget>[
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(
                                      'ทุกค่าย (${ThaiCarCatalog.models.length})',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    selected: selectedBrand.isEmpty,
                                    showCheckmark: false,
                                    onSelected: (_) => setSheetState(
                                      () => selectedBrand = '',
                                    ),
                                  ),
                                ),
                                ...ThaiCarCatalog.brands.map((String brand) {
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text(
                                        brand,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      selected: selectedBrand == brand,
                                      showCheckmark: false,
                                      onSelected: (_) => setSheetState(
                                        () => selectedBrand = brand,
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Scrollable Model Cards Grid
                          SizedBox(
                            height: 196,
                            child: filteredModels.isEmpty
                                ? const Center(
                                    child: Text(
                                      'ไม่พบรุ่นรถที่ค้นหา ลองพิมพ์ชื่อยี่ห้อหรือรุ่นอื่น',
                                    ),
                                  )
                                : GridView.builder(
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      crossAxisSpacing: 8,
                                      mainAxisSpacing: 8,
                                      childAspectRatio: 2.55,
                                    ),
                                    itemCount: filteredModels.length,
                                    itemBuilder: (BuildContext context, int i) {
                                      final ThaiCarModel m = filteredModels[i];
                                      final bool active =
                                          cfg.carModelId == m.id;
                                      final Color ptColor =
                                          ThaiCarCatalog.powertrainColor(
                                        m.powertrain,
                                      );
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () => widget.configStore.update(
                                          cfg.copyWith(
                                            character: LauncherCharacter.car,
                                            carModelId: m.id,
                                            carColorValue: m.defaultColorValue,
                                          ),
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: active
                                                ? const Color(0xFF10B981)
                                                    .withValues(alpha: 0.14)
                                                : (isDark
                                                    ? const Color(0xFF151F33)
                                                    : const Color(0xFFF8FAFC)),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            border: Border.all(
                                              color: active
                                                  ? const Color(0xFF10B981)
                                                  : (isDark
                                                      ? const Color(0xFF26334D)
                                                      : const Color(
                                                          0xFFE2E8F0,
                                                        )),
                                              width: active ? 1.8 : 1,
                                            ),
                                          ),
                                          child: Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: <Widget>[
                                                    Text(
                                                      m.brand,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: isDark
                                                            ? Colors.white60
                                                            : const Color(
                                                                0xFF64748B,
                                                              ),
                                                      ),
                                                    ),
                                                    Text(
                                                      m.model,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: ptColor.withValues(
                                                    alpha: 0.16,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  m.powertrain,
                                                  style: TextStyle(
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w800,
                                                    color: ptColor,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          const SizedBox(height: 16),

                          // Car Paint Swatches (Chery Q 5 official colors + classic Thai paints)
                          const Text(
                            'สีตัวถังรถ (รวม 5 สีแท้ของ Chery Q)',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children:
                                ThaiCarCatalog.paintColorPresets.map((preset) {
                              final bool selected =
                                  cfg.carColorValue == preset.value;
                              return InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => widget.configStore.update(
                                  cfg.copyWith(carColorValue: preset.value),
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: selected
                                          ? const Color(0xFF10B981)
                                          : Colors.grey.withValues(alpha: 0.35),
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Container(
                                        width: 16,
                                        height: 16,
                                        decoration: BoxDecoration(
                                          color: Color(preset.value),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.black26,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        preset.name,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ] else ...<Widget>[
                          // Cute Animated Animals Picker
                          const Text(
                            'เลือกสัตว์น่ารัก (วิ่ง/กระโดดขยับตัวตอนขับ)',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: LauncherCharacter.values
                                .where((LauncherCharacter c) => c.isAnimal)
                                .map((LauncherCharacter c) {
                              return ChoiceChip(
                                avatar: const Icon(Icons.pets_rounded, size: 16),
                                label: Text(c.displayName),
                                selected: cfg.character == c,
                                onSelected: (_) => widget.configStore.update(
                                  cfg.copyWith(character: c),
                                ),
                              );
                            }).toList(),
                          ),
                        ],

                        const SizedBox(height: 16),
                        Text(
                          cfg.character.isVehicle
                              ? 'สีไฟวงเข็มทิศ 3 มิติ'
                              : 'สีไฟวงเข็มทิศ & ผ้าพันคอน้อง',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children:
                              LauncherConfig.glowColorPresets.map((preset) {
                            final bool selected =
                                cfg.glowColorValue == preset.value;
                            return InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => widget.configStore.update(
                                cfg.copyWith(glowColorValue: preset.value),
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: selected
                                        ? Color(preset.value)
                                        : Colors.grey.withValues(alpha: 0.35),
                                    width: selected ? 2 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Container(
                                      width: 16,
                                      height: 16,
                                      decoration: BoxDecoration(
                                        color: Color(preset.value),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      preset.name,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: 16),
                        const Text(
                          'ฉากพื้นหลัง',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: LauncherBackdrop.values.map((bg) {
                            return ChoiceChip(
                              label: Text(bg.displayName),
                              selected: cfg.backdrop == bg,
                              onSelected: (_) => widget.configStore.update(
                                cfg.copyWith(backdrop: bg),
                              ),
                            );
                          }).toList(),
                        ),

                        if (_testDrivePreview) ...<Widget>[
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              const Text(
                                'ความเร็วทดลองวิ่ง',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                '${_testDriveSpeedKmh.toStringAsFixed(0)} km/h',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: _testDriveSpeedKmh,
                            min: 5,
                            max: 120,
                            divisions: 23,
                            onChanged: (double v) {
                              setState(() => _testDriveSpeedKmh = v);
                              setSheetState(() {});
                            },
                          ),
                        ],

                        const SizedBox(height: 12),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('แสดงสภาพอากาศ & PM 2.5'),
                          value: cfg.showWeather,
                          onChanged: (bool v) => widget.configStore.update(
                            cfg.copyWith(showWeather: v),
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('แสดงความเร็วเฉลี่ยและระยะทางทริป'),
                          value: cfg.showTripStats,
                          onChanged: (bool v) => widget.configStore.update(
                            cfg.copyWith(showTripStats: v),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
    carSearchCtrl.dispose();
  }
}

class _TripStatRow extends StatelessWidget {
  const _TripStatRow({
    required this.label,
    required this.icon,
    required this.fgPrimary,
    required this.fgMuted,
  });

  final String label;
  final IconData icon;
  final Color fgPrimary;
  final Color fgMuted;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            color: fgPrimary,
          ),
        ),
        const SizedBox(width: 6),
        Icon(icon, size: 15, color: fgMuted),
      ],
    );
  }
}

class _StageMiniButton extends StatelessWidget {
  const _StageMiniButton({
    required this.icon,
    required this.tooltip,
    required this.darkSurface,
    required this.accent,
    required this.onTap,
    this.label,
    this.highlighted = false,
  });

  final IconData icon;
  final String tooltip;
  final bool darkSurface;
  final Color accent;
  final VoidCallback onTap;
  final String? label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final Color bg = highlighted
        ? accent.withValues(alpha: darkSurface ? 0.24 : 0.18)
        : (darkSurface
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.72));
    final Color fg = highlighted
        ? (darkSurface ? accent : const Color(0xFF0F172A))
        : (darkSurface ? Colors.white : const Color(0xFF1E293B));

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: EdgeInsets.symmetric(horizontal: label != null ? 10 : 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: highlighted
                  ? accent.withValues(alpha: 0.65)
                  : (darkSurface
                      ? Colors.white12
                      : Colors.black.withValues(alpha: 0.08)),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 18, color: fg),
              if (label != null) ...<Widget>[
                const SizedBox(width: 5),
                Text(
                  label!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DockAppButton extends StatelessWidget {
  const _DockAppButton({
    required this.icon,
    required this.bgColor,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color bgColor;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: bgColor.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}
