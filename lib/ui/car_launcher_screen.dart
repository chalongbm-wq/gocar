import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/launcher_config.dart';
import '../models/thai_car_catalog.dart';
import '../services/driving_state_service.dart';
import '../services/unified_media_controller.dart';
import '../services/weather_service.dart';
import 'widgets/animated_launcher_subject.dart';
import 'widgets/launcher_stage_painter.dart';

/// Customizable Photorealistic 3D Car Launcher Dashboard:
/// - True 3D perspective showroom compass turntable that adapts cleanly to EVERY
///   screen size (Portrait iPhone SE/Pro Max, Landscape iPhone, iPad, CarPlay/Auto)
/// - Official Chery Q studio cutout as default + 25+ Thailand car brands (90+ models)
///   rendered as photorealistic 3D studio PNGs + 4 Pixar-style 3D cute animals +
///   Custom Photo from iPhone Photos Library!
/// - Speed-reactive driving physics (suspension bounce, headlight beams, speed streaks,
///   Pixar bouncy running gait for pets)
/// - Live Clock, Open-Meteo Weather & PM2.5, Live Speedometer + Trip Computer
/// - Zero-overlap responsive bottom glass dock & controls
class CarLauncherScreen extends StatefulWidget {
  const CarLauncherScreen({
    super.key,
    required this.configStore,
    required this.drivingStateService,
    required this.unifiedMediaController,
    required this.themeModeNotifier,
    required this.onOpenRadioSheet,
    required this.onOpenBrowserUrl,
    required this.onSwitchTab,
    this.isActive = true,
  });

  final LauncherConfigStore configStore;
  final DrivingStateService drivingStateService;
  final UnifiedMediaController unifiedMediaController;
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
  double _motionPhase = 0.0;
  double _demoHeading = 0.0;

  // Local visual-only "Test Drive" preview so users can enjoy driving animations
  // indoors without affecting DrivingStateService's real safety gate.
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
      _motionPhase =
          (_motionPhase + dt * (effectiveSpeed * 0.22)) % (math.pi * 200);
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

  Future<void> _pickCustomPhotoFromDevice(LauncherConfig cfg) async {
    final PermissionState ps = await PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.image,
          mediaLocation: false,
        ),
      ),
    );
    if (!mounted) return;
    if (ps != PermissionState.authorized && ps != PermissionState.limited) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กรุณาอนุญาตสิทธิ์เข้าถึงรูปภาพเพื่อเลือกรูปรถ/สัตว์เลี้ยง'),
        ),
      );
      return;
    }

    final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      onlyAll: true,
    );
    if (paths.isEmpty || !mounted) return;
    final List<AssetEntity> photos =
        await paths.first.getAssetListPaged(page: 0, size: 36);
    if (photos.isEmpty || !mounted) return;

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final AssetEntity? picked = await showModalBottomSheet<AssetEntity>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: isDark ? const Color(0xFF0E1627) : Colors.white,
      builder: (BuildContext ctx) {
        return FractionallySizedBox(
          heightFactor: 0.72,
          child: Column(
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.photo_library_rounded, color: Color(0xFF10B981)),
                    SizedBox(width: 8),
                    Text(
                      'เลือกรูปรถหรือสัตว์เลี้ยงจากเครื่อง',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: photos.length,
                  itemBuilder: (BuildContext context, int i) {
                    return FutureBuilder(
                      future: photos[i].thumbnailDataWithSize(
                        const ThumbnailSize(220, 220),
                        quality: 75,
                      ),
                      builder: (_, snapshot) {
                        final bytes = snapshot.data;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.of(ctx).pop(photos[i]),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: bytes != null
                                ? Image.memory(bytes, fit: BoxFit.cover)
                                : Container(color: Colors.black12),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (picked == null || !mounted) return;
    final File? file = await picked.file;
    if (file != null && await file.exists()) {
      await widget.configStore.update(
        cfg.copyWith(
          character: LauncherCharacter.customPhoto,
          customPhotoPath: file.path,
        ),
      );
    }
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
                final double maxW = constraints.maxWidth;
                final double maxH = constraints.maxHeight;
                final bool isLandscape = maxW > maxH;
                final bool isCompactHeight = maxH < 640;
                final bool isWideDock = maxW >= 540;

                return Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    // 1. Dynamic Atmospheric Backdrop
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

                    // 2. Responsive Zero-Overlap Dashboard Column
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isLandscape ? 20 : 14,
                        isLandscape ? 10 : 12,
                        isLandscape ? 20 : 14,
                        isLandscape ? 10 : 84,
                      ),
                      child: Column(
                        children: <Widget>[
                          // Top HUD: Clock + Weather (Left) | Speed + Trip (Right)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: _buildClockAndWeather(
                                  cfg: cfg,
                                  fgPrimary: fgPrimary,
                                  fgMuted: fgMuted,
                                  compact: !isLandscape || isCompactHeight,
                                ),
                              ),
                              _buildSpeedAndTrip(
                                cfg: cfg,
                                telemetry: telemetry,
                                displaySpeed: displaySpeed,
                                fgPrimary: fgPrimary,
                                fgMuted: fgMuted,
                                compact: !isLandscape || isCompactHeight,
                              ),
                            ],
                          ),

                          // Center 3D Tilted Turntable + Photorealistic 3D Car / Cute Animal!
                          Expanded(
                            child: LayoutBuilder(
                              builder: (_, BoxConstraints stageBox) {
                                return GestureDetector(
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
                                        return Stack(
                                          alignment: Alignment.center,
                                          children: <Widget>[
                                            // True 3D perspective floor compass turntable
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
                                                  showHeadlightBeam:
                                                      cfg.character.isVehicle,
                                                ),
                                              ),
                                            ),
                                            // Photorealistic 3D Vehicle / Cute 3D Animal / Custom Photo
                                            _buildStageSubject(
                                              cfg: cfg,
                                              stageSize: stageBox.biggest,
                                              speedKmh: displaySpeed,
                                              tapBounce: bounce,
                                              darkSurface: darkSurface,
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),

                          // Clean Centered Model/Mascot Badge Pill (Dedicated row — ZERO overlap!)
                          _buildModelBadgePill(
                            cfg: cfg,
                            darkSurface: darkSurface,
                            fgPrimary: fgPrimary,
                          ),
                          SizedBox(height: isCompactHeight ? 6 : 8),

                          // Clean Stage Controls Bar (Left: Customize + Reset | Right: Test Drive + Theme)
                          Row(
                            children: <Widget>[
                              _StageMiniButton(
                                icon: Icons.tune_rounded,
                                label: isWideDock ? 'ปรับแต่ง' : null,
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
                                  widget.drivingStateService.resetTrip();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('รีเซ็ตสถิติทริปแล้ว'),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                },
                              ),
                              const Spacer(),
                              _StageMiniButton(
                                icon: _testDrivePreview
                                    ? Icons.stop_rounded
                                    : Icons.speed_rounded,
                                label: _testDrivePreview
                                    ? 'หยุดทดลอง'
                                    : 'ทดลองวิ่ง',
                                tooltip: 'ทดลองวิ่งดูแอนิเมชันรถ/สัตว์ขยับตัว',
                                darkSurface: darkSurface,
                                accent: cfg.glowColor,
                                highlighted: _testDrivePreview,
                                onTap: () {
                                  setState(() {
                                    _testDrivePreview = !_testDrivePreview;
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
                                        backdrop: LauncherBackdrop.autoDayNight,
                                      ),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),

                          SizedBox(height: isCompactHeight ? 6 : 8),

                          // Responsive Bottom Glass Dock
                          _buildBottomGlassDock(
                            cfg: cfg,
                            darkSurface: darkSurface,
                            isWide: isWideDock,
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

  /// Renders the photorealistic 3D PNG car, 3D Pixar animal, or user's custom photo
  /// with true locked proportions resting right on top of the 3D tilted turntable!
  Widget _buildStageSubject({
    required LauncherConfig cfg,
    required Size stageSize,
    required double speedKmh,
    required double tapBounce,
    required bool darkSurface,
  }) {
    final bool isMoving = speedKmh >= 2.0;
    final double speedNorm = (speedKmh / 60.0).clamp(0.0, 1.5);

    // Position subject right on the 3D turntable center (centerY = 0.72 of stage height)
    final double turntableRx =
        math.min(stageSize.width * 0.46, stageSize.height * 1.18);
    final double maxSubjectW = cfg.character.isVehicle
        ? math.min(stageSize.width * 0.88, turntableRx * 1.72)
        : math.min(stageSize.width * 0.62, stageSize.height * 0.68);
    final double maxSubjectH = cfg.character.isVehicle
        ? math.min(stageSize.height * 0.66, maxSubjectW * 0.56)
        : math.min(stageSize.height * 0.66, maxSubjectW * 1.05);

    // Motion physics transform:
    // - Cars: crisp suspension micro-bounce + subtle acceleration pitch
    // - Cute 3D Animals: lively Pixar hop + squash-and-stretch + joyful trot sway!
    double offsetY = 0.0;
    double tiltRad = 0.0;
    double scaleX = 1.0;
    double scaleY = 1.0;

    if (cfg.character.isVehicle) {
      offsetY = isMoving
          ? math.sin(_motionPhase * 2.2) * (1.5 + speedNorm * 2.2)
          : math.sin(_ambientController.value * math.pi * 2) * 1.2;
      tiltRad = isMoving
          ? -0.008 * speedNorm + math.sin(_motionPhase * 1.4) * 0.008
          : 0.0;
      offsetY -= tapBounce * 14.0;
    } else {
      if (isMoving) {
        final double hopWave = math.sin(_motionPhase * 2.0).abs();
        offsetY = -hopWave * (10.0 + speedNorm * 12.0);
        tiltRad = math.sin(_motionPhase * 2.0) * (0.055 + speedNorm * 0.03);
        // Subtle Pixar squash-and-stretch!
        scaleY = 1.0 + (hopWave - 0.5) * 0.07;
        scaleX = 1.0 - (hopWave - 0.5) * 0.05;
      } else {
        final double breathe = math.sin(_ambientController.value * math.pi * 2);
        offsetY = breathe * 2.5;
        scaleY = 1.0 + breathe * 0.018;
        scaleX = 1.0 - breathe * 0.012;
      }
      offsetY -= tapBounce * 20.0;
    }

    final Widget animatedSubject = AnimatedLauncherSubject(
      config: cfg,
      speedKmh: speedKmh,
      motionPhase: _motionPhase,
      ambientPhase: _ambientController.value,
    );

    // Align bottom of subject directly onto the 3D turntable surface (74% down stage)
    final double bottomInset = stageSize.height * 0.25;

    return Positioned(
      bottom: bottomInset,
      child: Transform.translate(
        offset: Offset(0, offsetY),
        child: Transform.rotate(
          angle: tiltRad,
          child: Transform.scale(
            scaleX: scaleX,
            scaleY: scaleY,
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: maxSubjectW,
              height: maxSubjectH,
              child: animatedSubject,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModelBadgePill({
    required LauncherConfig cfg,
    required bool darkSurface,
    required Color fgPrimary,
  }) {
    final String label = cfg.character.isVehicle
        ? cfg.carModel.fullName
        : cfg.character.displayName;
    final String? pt = cfg.character.isVehicle ? cfg.carModel.powertrain : null;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: _openCustomizerSheet,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: darkSurface
              ? Colors.black.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: darkSurface
                ? cfg.glowColor.withValues(alpha: 0.45)
                : Colors.black12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              cfg.character.isVehicle
                  ? Icons.directions_car_filled_rounded
                  : (cfg.character.isCustomPhoto
                      ? Icons.photo_rounded
                      : Icons.pets_rounded),
              size: 14,
              color: darkSurface ? cfg.glowColor : const Color(0xFF0284C7),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fgPrimary,
                ),
              ),
            ),
            if (pt != null) ...<Widget>[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: ThaiCarCatalog.powertrainColor(pt)
                      .withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  pt,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: ThaiCarCatalog.powertrainColor(pt),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 3),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 15,
              color: fgPrimary.withValues(alpha: 0.65),
            ),
          ],
        ),
      ),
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
            fontSize: compact ? 36 : 46,
            height: 1.0,
            fontWeight: FontWeight.w300,
            letterSpacing: -1.4,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            color: fgPrimary,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          _formatDate(_now),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compact ? 11.5 : 13,
            fontWeight: FontWeight.w500,
            color: fgMuted,
          ),
        ),
        if (cfg.showWeather) ...<Widget>[
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _refreshWeather(force: true),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(_weather.icon, size: 15, color: Colors.amberAccent),
                    const SizedBox(width: 5),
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
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.water_drop_outlined, size: 13, color: fgMuted),
                    const SizedBox(width: 5),
                    Text(
                      '${_weather.rainChancePercent}% โอกาสฝนตก',
                      style: TextStyle(fontSize: 11, color: fgMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.air_rounded, size: 13, color: _weather.pm25Color),
                    const SizedBox(width: 5),
                    Text(
                      '${_weather.pm25.toStringAsFixed(0)} ',
                      style: TextStyle(
                        fontSize: 11.5,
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
            fontSize: compact ? 38 : 50,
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
          const SizedBox(height: 8),
          _TripStatRow(
            label: 'avg ${avgSpeed.toStringAsFixed(0)} km/h',
            icon: Icons.speed_rounded,
            fgPrimary: fgPrimary,
            fgMuted: fgMuted,
          ),
          const SizedBox(height: 3),
          _TripStatRow(
            label: '$mins min',
            icon: Icons.timer_outlined,
            fgPrimary: fgPrimary,
            fgMuted: fgMuted,
          ),
          const SizedBox(height: 3),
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
    required bool isWide,
  }) {
    final Color dockBg = darkSurface
        ? const Color(0xCC0D1821)
        : const Color(0xEBFFFFFF);
    final Color dockBorder = darkSurface
        ? cfg.glowColor.withValues(alpha: 0.30)
        : const Color(0xFFD5DDE8);
    final double btnSize = isWide ? 42 : 36;

    // Wide / Landscape Car Screen: Single sleek horizontal dock
    if (isWide) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: dockBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: dockBorder, width: 1.2),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: darkSurface ? 0.35 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: <Widget>[
            _DockAppButton(
              icon: Icons.play_arrow_rounded,
              bgColor: const Color(0xFFFF0000),
              tooltip: 'YouTube',
              size: btnSize,
              onTap: () => widget.onOpenBrowserUrl('https://m.youtube.com'),
            ),
            const SizedBox(width: 6),
            _DockAppButton(
              icon: Icons.send_rounded,
              bgColor: const Color(0xFF229ED9),
              tooltip: 'Telegram',
              size: btnSize,
              onTap: () => widget.onOpenBrowserUrl('https://web.telegram.org'),
            ),
            const SizedBox(width: 6),
            _DockAppButton(
              icon: Icons.ondemand_video_rounded,
              bgColor: const Color(0xFF6366F1),
              tooltip: 'วิดีโอในเครื่อง',
              size: btnSize,
              onTap: () => widget.onSwitchTab(2),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildDockMediaPill(cfg, darkSurface, isWide: true),
            ),
            const SizedBox(width: 10),
            _DockAppButton(
              icon: Icons.radio_rounded,
              bgColor: const Color(0xFF16A34A),
              tooltip: 'คลังสถานีวิทยุ GoCar',
              size: btnSize,
              onTap: widget.onOpenRadioSheet,
            ),
            const SizedBox(width: 6),
            _DockAppButton(
              icon: Icons.ev_station_rounded,
              bgColor: const Color(0xFF0284C7),
              tooltip: 'แผนที่จุดชาร์จ EV',
              size: btnSize,
              onTap: () => widget.onSwitchTab(3),
            ),
          ],
        ),
      );
    }

    // Portrait Phone: Clean 2-tier Glass Dock so the center Media Player ALWAYS
    // shows full song/video title + Previous (|<), Play/Pause, Next (>|) buttons!
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: dockBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: dockBorder, width: 1.2),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: darkSurface ? 0.35 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _buildDockMediaPill(cfg, darkSurface, isWide: false),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              _DockAppButton(
                icon: Icons.play_arrow_rounded,
                bgColor: const Color(0xFFFF0000),
                tooltip: 'YouTube',
                size: btnSize,
                onTap: () => widget.onOpenBrowserUrl('https://m.youtube.com'),
              ),
              _DockAppButton(
                icon: Icons.send_rounded,
                bgColor: const Color(0xFF229ED9),
                tooltip: 'Telegram',
                size: btnSize,
                onTap: () => widget.onOpenBrowserUrl('https://web.telegram.org'),
              ),
              _DockAppButton(
                icon: Icons.radio_rounded,
                bgColor: const Color(0xFF16A34A),
                tooltip: 'คลังสถานีวิทยุ GoCar',
                size: btnSize,
                onTap: widget.onOpenRadioSheet,
              ),
              _DockAppButton(
                icon: Icons.ondemand_video_rounded,
                bgColor: const Color(0xFF6366F1),
                tooltip: 'วิดีโอในเครื่อง',
                size: btnSize,
                onTap: () => widget.onSwitchTab(2),
              ),
              _DockAppButton(
                icon: Icons.ev_station_rounded,
                bgColor: const Color(0xFF0284C7),
                tooltip: 'แผนที่จุดชาร์จ EV',
                size: btnSize,
                onTap: () => widget.onSwitchTab(3),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDockMediaPill(
    LauncherConfig cfg,
    bool darkSurface, {
    required bool isWide,
  }) {
    final Color pillBg = darkSurface
        ? const Color(0xFF091118)
        : const Color(0xFFF1F5F9);
    final Color titleColor =
        darkSurface ? Colors.white : const Color(0xFF0F172A);
    final Color subColor =
        darkSurface ? Colors.white60 : const Color(0xFF64748B);

    return ValueListenableBuilder<UnifiedMediaState>(
      valueListenable: widget.unifiedMediaController.state,
      builder: (_, UnifiedMediaState media, __) {
        final IconData sourceIcon;
        final Color sourceColor;
        switch (media.source) {
          case ActiveMediaSource.browser:
            sourceIcon = Icons.public_rounded;
            sourceColor = const Color(0xFFFF0000);
          case ActiveMediaSource.localVideo:
            sourceIcon = Icons.ondemand_video_rounded;
            sourceColor = const Color(0xFF6366F1);
          case ActiveMediaSource.radio:
            sourceIcon = Icons.radio_rounded;
            sourceColor = const Color(0xFF16A34A);
        }

        void openActiveSource() {
          switch (media.source) {
            case ActiveMediaSource.browser:
              widget.onSwitchTab(1);
            case ActiveMediaSource.localVideo:
              widget.onSwitchTab(2);
            case ActiveMediaSource.radio:
              widget.onOpenRadioSheet();
          }
        }

        return InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: openActiveSource,
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: sourceColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(sourceIcon, size: 16, color: sourceColor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        media.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      Row(
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 0.5,
                            ),
                            decoration: BoxDecoration(
                              color: sourceColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              media.source.badgeLabel,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: sourceColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              media.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10, color: subColor),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  tooltip: 'กลับ / ก่อนหน้า',
                  icon: Icon(
                    Icons.skip_previous_rounded,
                    size: 22,
                    color: titleColor,
                  ),
                  onPressed: widget.unifiedMediaController.skipPrevious,
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  tooltip: media.isPlaying ? 'พัก' : 'เล่น',
                  icon: Icon(
                    media.isPlaying
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    size: 32,
                    color:
                        darkSurface ? cfg.glowColor : const Color(0xFF0F172A),
                  ),
                  onPressed: widget.unifiedMediaController.togglePlayPause,
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  tooltip: 'ถัดไป',
                  icon: Icon(
                    Icons.skip_next_rounded,
                    size: 22,
                    color: titleColor,
                  ),
                  onPressed: widget.unifiedMediaController.skipNext,
                ),
              ],
            ),
          ),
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
                final int modeIdx = cfg.character.isVehicle
                    ? 0
                    : (cfg.character.isAnimal ? 1 : 2);

                return DraggableScrollableSheet(
                  expand: false,
                  initialChildSize: 0.85,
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
                                'ปรับแต่ง GoCar 3D Launcher',
                                style: TextStyle(
                                  fontSize: 18,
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
                        const SizedBox(height: 12),

                        // Mode Toggle: Thailand Cars | 3D Cute Animals | My Own Photo
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<int>(
                            segments: const <ButtonSegment<int>>[
                              ButtonSegment<int>(
                                value: 0,
                                icon: Icon(Icons.directions_car_rounded, size: 17),
                                label: Text('รถยนต์ไทย', style: TextStyle(fontSize: 12)),
                              ),
                              ButtonSegment<int>(
                                value: 1,
                                icon: Icon(Icons.pets_rounded, size: 17),
                                label: Text('สัตว์ 3D', style: TextStyle(fontSize: 12)),
                              ),
                              ButtonSegment<int>(
                                value: 2,
                                icon: Icon(Icons.photo_rounded, size: 17),
                                label: Text('รูปของฉัน', style: TextStyle(fontSize: 12)),
                              ),
                            ],
                            selected: <int>{modeIdx},
                            onSelectionChanged: (Set<int> sel) {
                              final int next = sel.first;
                              if (next == 0) {
                                widget.configStore.update(
                                  cfg.copyWith(character: LauncherCharacter.car),
                                );
                              } else if (next == 1) {
                                widget.configStore.update(
                                  cfg.copyWith(
                                    character: LauncherCharacter.shibaInu,
                                  ),
                                );
                              } else {
                                _pickCustomPhotoFromDevice(cfg);
                              }
                            },
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (modeIdx == 0) ...<Widget>[
                          // Live 3D Preview Card of selected Car
                          Container(
                            height: 112,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: isDark
                                    ? const <Color>[
                                        Color(0xFF0A1420),
                                        Color(0xFF132436),
                                      ]
                                    : const <Color>[
                                        Color(0xFFE8EFF6),
                                        Color(0xFFF8FAFC),
                                      ],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: cfg.glowColor.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  flex: 5,
                                  child: Image.asset(
                                    cfg.carModel.bodyStyle.assetPath,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  flex: 4,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        cfg.carModel.brand,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? Colors.white60
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                      Text(
                                        cfg.carModel.model,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: ThaiCarCatalog.powertrainColor(
                                            cfg.carModel.powertrain,
                                          ).withValues(alpha: 0.18),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          cfg.carModel.powertrain,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color:
                                                ThaiCarCatalog.powertrainColor(
                                              cfg.carModel.powertrain,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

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

                          // Brand Filter Chips
                          SizedBox(
                            height: 36,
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

                          // Scrollable Model Grid
                          SizedBox(
                            height: 184,
                            child: filteredModels.isEmpty
                                ? const Center(
                                    child: Text('ไม่พบรุ่นรถที่ค้นหา'),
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
                                            carColorValue: m
                                                .bodyStyle
                                                .naturalPaintColorValue,
                                          ),
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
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
                          const SizedBox(height: 14),

                          // Car Paint Swatches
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
                                        width: 15,
                                        height: 15,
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
                        ] else if (modeIdx == 1) ...<Widget>[
                          // 3D Pixar Cute Animals Visual Card Grid!
                          const Text(
                            'เลือกสัตว์น่ารัก 3D (กระโดด/วิ่งดุ๊กดิ๊กตามความเร็วรถ)',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 1.25,
                            children: LauncherCharacter.values
                                .where((LauncherCharacter c) => c.isAnimal)
                                .map((LauncherCharacter pet) {
                              final bool selected = cfg.character == pet;
                              return InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => widget.configStore.update(
                                  cfg.copyWith(character: pet),
                                ),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? const Color(0xFF10B981)
                                            .withValues(alpha: 0.16)
                                        : (isDark
                                            ? const Color(0xFF151F33)
                                            : const Color(0xFFF8FAFC)),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: selected
                                          ? const Color(0xFF10B981)
                                          : (isDark
                                              ? const Color(0xFF26334D)
                                              : const Color(0xFFE2E8F0)),
                                      width: selected ? 2 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    children: <Widget>[
                                      Expanded(
                                        child: Image.asset(
                                          pet.petAssetPath!,
                                          fit: BoxFit.contain,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        pet.displayName,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ] else ...<Widget>[
                          // Custom User Photo Section
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF151F33)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              children: <Widget>[
                                const Text(
                                  'ใช้รูปรถจริงหรือรูปสัตว์เลี้ยงของคุณจากเครื่อง',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: () =>
                                      _pickCustomPhotoFromDevice(cfg),
                                  icon: const Icon(Icons.photo_library_rounded),
                                  label: const Text('เลือกรูปจากอัลบั้มในเครื่อง'),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 16),
                        const Text(
                          'สีไฟจานเข็มทิศ 3 มิติ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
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
                                      width: 15,
                                      height: 15,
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
                          const SizedBox(height: 14),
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

                        const SizedBox(height: 10),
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
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            color: fgPrimary,
          ),
        ),
        const SizedBox(width: 5),
        Icon(icon, size: 14, color: fgMuted),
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
            : Colors.white.withValues(alpha: 0.78));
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
    this.size = 40,
  });

  final IconData icon;
  final Color bgColor;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(13),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: bgColor.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: size * 0.52),
        ),
      ),
    );
  }
}
