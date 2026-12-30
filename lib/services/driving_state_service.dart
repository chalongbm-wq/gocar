import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the active user is operating the vehicle or riding as a passenger.
enum UserCarRole {
  /// Driver mode: video picture is shown only when speed < [speedCutoffKmh],
  /// and automatically switches to audio-only when moving faster.
  driver,

  /// Passenger mode: explicitly confirmed passenger can keep viewing video.
  passenger,
}

/// Vehicle motion state derived from Car Hardware or GPS speed.
enum DrivingSafetyState {
  /// Vehicle speed is below the configured threshold (or Gear P).
  parked,

  /// Vehicle speed reached/exceeded the configured threshold (or Gear D/R).
  moving,

  /// Sensor state not yet confirmed — fail-closed for Driver mode.
  unknown,
}

class DrivingTelemetry {
  const DrivingTelemetry({
    required this.state,
    required this.speedKmh,
    required this.speedCutoffKmh,
    required this.role,
    required this.source,
    this.headingDegrees = 0.0,
    this.tripDistanceKm = 0.0,
    this.tripAverageSpeedKmh = 0.0,
    this.tripDurationMinutes = 0,
    this.latitude,
    this.longitude,
  });

  final DrivingSafetyState state;
  final double speedKmh;
  final double speedCutoffKmh;
  final UserCarRole role;
  final String source;
  final double headingDegrees;
  final double tripDistanceKm;
  final double tripAverageSpeedKmh;
  final int tripDurationMinutes;
  final double? latitude;
  final double? longitude;

  /// True when the vehicle is stopped / below the configured speed cutoff.
  bool get isParked => state == DrivingSafetyState.parked;

  /// Whether video frames should be displayed right now.
  ///
  /// - Passenger mode: always true (explicitly confirmed passenger).
  /// - Driver mode: true only when confirmed stopped / below [speedCutoffKmh].
  bool get shouldShowVideo =>
      role == UserCarRole.passenger || state == DrivingSafetyState.parked;

  /// True when Driver mode has cut out video picture and switched to audio-only.
  bool get isAudioOnlyCutoff =>
      role == UserCarRole.driver && !shouldShowVideo;

  DrivingTelemetry copyWith({
    DrivingSafetyState? state,
    double? speedKmh,
    double? speedCutoffKmh,
    UserCarRole? role,
    String? source,
    double? headingDegrees,
    double? tripDistanceKm,
    double? tripAverageSpeedKmh,
    int? tripDurationMinutes,
    double? latitude,
    double? longitude,
  }) {
    return DrivingTelemetry(
      state: state ?? this.state,
      speedKmh: speedKmh ?? this.speedKmh,
      speedCutoffKmh: speedCutoffKmh ?? this.speedCutoffKmh,
      role: role ?? this.role,
      source: source ?? this.source,
      headingDegrees: headingDegrees ?? this.headingDegrees,
      tripDistanceKm: tripDistanceKm ?? this.tripDistanceKm,
      tripAverageSpeedKmh: tripAverageSpeedKmh ?? this.tripAverageSpeedKmh,
      tripDurationMinutes: tripDurationMinutes ?? this.tripDurationMinutes,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is DrivingTelemetry &&
        other.state == state &&
        other.speedKmh == speedKmh &&
        other.speedCutoffKmh == speedCutoffKmh &&
        other.role == role &&
        other.source == source &&
        other.headingDegrees == headingDegrees &&
        other.tripDistanceKm == tripDistanceKm &&
        other.tripAverageSpeedKmh == tripAverageSpeedKmh &&
        other.tripDurationMinutes == tripDurationMinutes;
  }

  @override
  int get hashCode => Object.hash(
        state,
        speedKmh,
        speedCutoffKmh,
        role,
        source,
        headingDegrees,
        tripDistanceKm,
        tripAverageSpeedKmh,
        tripDurationMinutes,
      );
}

/// Monitors vehicle speed, parked status, and Driver/Passenger mode via:
/// 1. Native car hardware bridge (`com.gocar.app/car_hardware`) when available
/// 2. GPS speed stream (`geolocator`)
/// 3. Debug-only speed simulator (strictly disabled in release builds)
class DrivingStateService {
  static const MethodChannel _hardwareChannel =
      MethodChannel('com.gocar.app/car_hardware');

  static const String _roleKey = 'gocar_user_role_v1';
  static const String _cutoffKey = 'gocar_speed_cutoff_kmh_v1';

  /// Default speed threshold (km/h) at which Driver mode cuts video to audio-only.
  static const double defaultSpeedCutoffKmh = 10.0;

  /// Presets selectable by the driver in the UI.
  static const List<double> speedCutoffPresets = <double>[
    3.0,
    5.0,
    10.0,
    15.0,
    20.0,
    30.0,
  ];

  final ValueNotifier<DrivingTelemetry> telemetry =
      ValueNotifier<DrivingTelemetry>(
    const DrivingTelemetry(
      state: DrivingSafetyState.unknown,
      speedKmh: 0.0,
      speedCutoffKmh: defaultSpeedCutoffKmh,
      role: UserCarRole.driver,
      source: 'fail_closed',
    ),
  );

  /// Fires ONLY when video visibility actually flips (`true <-> false`).
  /// Video & Browser screens listen to this instead of [telemetry] so continuous
  /// GPS speed ticks never rebuild the video surface or cause frame drops.
  final ValueNotifier<bool> videoAllowed = ValueNotifier<bool>(false);

  void _emitTelemetry(DrivingTelemetry next) {
    telemetry.value = next;
    final bool nextAllowed = next.shouldShowVideo;
    if (videoAllowed.value != nextAllowed) {
      videoAllowed.value = nextAllowed;
    }
  }

  SharedPreferences? _prefs;
  StreamSubscription<Position>? _gpsSub;
  double? _debugSpeedKmh;
  bool? _lastNativeParked;
  double? _lastMeasuredSpeedKmh;
  bool _hasNativeHardwareSignal = false;
  DateTime _tripStartedAt = DateTime.now();
  Position? _lastTripPosition;
  double _tripDistanceMeters = 0.0;

  /// Resets the live Launcher trip odometer, duration, and average speed.
  void resetTrip() {
    _tripStartedAt = DateTime.now();
    _tripDistanceMeters = 0.0;
    _lastTripPosition = null;
    _emitTelemetry(
      telemetry.value.copyWith(
        tripDistanceKm: 0.0,
        tripAverageSpeedKmh: 0.0,
        tripDurationMinutes: 0,
      ),
    );
  }

  Future<void> initialize([SharedPreferences? preferences]) async {
    _prefs = preferences ?? await SharedPreferences.getInstance();

    final String savedRole = _prefs?.getString(_roleKey) ?? 'driver';
    final UserCarRole role =
        savedRole == 'passenger' ? UserCarRole.passenger : UserCarRole.driver;
    final double savedCutoff =
        _prefs?.getDouble(_cutoffKey) ?? defaultSpeedCutoffKmh;

    _emitTelemetry(
      telemetry.value.copyWith(
        role: role,
        speedCutoffKmh: savedCutoff,
      ),
    );

    _hardwareChannel.setMethodCallHandler(_handleHardwareCall);
    await _startGpsFallback();
  }

  /// Pure evaluation helper (unit-testable) implementing the speed threshold & fail-closed rule.
  static DrivingSafetyState evaluateState({
    required double? speedKmh,
    double speedCutoffKmh = defaultSpeedCutoffKmh,
    bool? nativeIsParked,
  }) {
    if (nativeIsParked != null) {
      return nativeIsParked
          ? DrivingSafetyState.parked
          : DrivingSafetyState.moving;
    }
    if (speedKmh == null || speedKmh.isNaN || speedKmh < 0) {
      return DrivingSafetyState.unknown;
    }
    return speedKmh < speedCutoffKmh
        ? DrivingSafetyState.parked
        : DrivingSafetyState.moving;
  }

  /// Switches between [UserCarRole.driver] and [UserCarRole.passenger].
  Future<void> setRole(UserCarRole role) async {
    await _prefs?.setString(
      _roleKey,
      role == UserCarRole.passenger ? 'passenger' : 'driver',
    );
    _emitTelemetry(telemetry.value.copyWith(role: role));
  }

  /// Updates the speed threshold (km/h) where Driver mode cuts video picture to audio-only.
  Future<void> setSpeedCutoffKmh(double cutoffKmh) async {
    final double clamped = cutoffKmh.clamp(1.0, 60.0);
    await _prefs?.setDouble(_cutoffKey, clamped);

    final double? effectiveSpeed = _debugSpeedKmh ?? _lastMeasuredSpeedKmh;
    final DrivingSafetyState recalculated = evaluateState(
      speedKmh: effectiveSpeed,
      speedCutoffKmh: clamped,
      nativeIsParked: _debugSpeedKmh != null ? null : _lastNativeParked,
    );

    _emitTelemetry(
      telemetry.value.copyWith(
        speedCutoffKmh: clamped,
        state: recalculated,
      ),
    );
  }

  /// Debug-only speed simulator (0..120 km/h) so developers can test the
  /// seamless Video <-> Audio-Only transition on an emulator or desk device.
  void setDebugSpeedKmh(double? speedKmh) {
    if (!kDebugMode) {
      return;
    }
    _debugSpeedKmh = speedKmh;
    if (speedKmh == null) {
      _emitTelemetry(
        telemetry.value.copyWith(
          state: evaluateState(
            speedKmh: _lastMeasuredSpeedKmh,
            speedCutoffKmh: telemetry.value.speedCutoffKmh,
            nativeIsParked: _lastNativeParked,
          ),
          speedKmh: _lastMeasuredSpeedKmh ?? 0.0,
          source: _lastMeasuredSpeedKmh == null ? 'fail_closed' : 'gps',
        ),
      );
      return;
    }

    final double clamped = speedKmh.clamp(0.0, 180.0);
    _emitTelemetry(
      telemetry.value.copyWith(
        state: evaluateState(
          speedKmh: clamped,
          speedCutoffKmh: telemetry.value.speedCutoffKmh,
        ),
        speedKmh: clamped,
        source: 'debug_simulator',
      ),
    );
  }

  /// Convenience debug toggle (0 km/h parked vs 45 km/h moving).
  void setDebugParkedOverride(bool? parked) {
    if (parked == null) {
      setDebugSpeedKmh(null);
    } else {
      setDebugSpeedKmh(parked ? 0.0 : 45.0);
    }
  }

  Future<dynamic> _handleHardwareCall(MethodCall call) async {
    if (call.method == 'onCarDrivingStateChanged' &&
        call.arguments is Map<dynamic, dynamic>) {
      final Map<dynamic, dynamic> map = call.arguments as Map<dynamic, dynamic>;
      final bool? parked = map['isParked'] as bool?;
      final double speedKmh = (map['speedKmh'] as num?)?.toDouble() ?? 0.0;

      _hasNativeHardwareSignal = true;
      _lastNativeParked = parked;
      _lastMeasuredSpeedKmh = speedKmh;

      if (_debugSpeedKmh != null) {
        return true;
      }

      _emitTelemetry(
        telemetry.value.copyWith(
          state: evaluateState(
            speedKmh: speedKmh,
            speedCutoffKmh: telemetry.value.speedCutoffKmh,
            nativeIsParked: parked,
          ),
          speedKmh: speedKmh,
          source: 'car_hardware',
        ),
      );
      return true;
    }
    return null;
  }

  Future<void> _startGpsFallback() async {
    try {
      final bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        return;
      }
      final LocationPermission permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return;
      }

      _gpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 2,
        ),
      ).listen((Position position) {
        final double speedKmh =
            position.speed >= 0 ? position.speed * 3.6 : -1.0;
        _lastMeasuredSpeedKmh = speedKmh >= 0 ? speedKmh : null;

        if (_lastTripPosition != null) {
          final double deltaMeters = Geolocator.distanceBetween(
            _lastTripPosition!.latitude,
            _lastTripPosition!.longitude,
            position.latitude,
            position.longitude,
          );
          if (deltaMeters > 1.5 && deltaMeters < 500) {
            _tripDistanceMeters += deltaMeters;
          }
        }
        _lastTripPosition = position;

        final int elapsedSec =
            DateTime.now().difference(_tripStartedAt).inSeconds;
        final double tripKm = _tripDistanceMeters / 1000.0;
        final double avgKmh = elapsedSec > 5 && tripKm > 0.01
            ? (tripKm / (elapsedSec / 3600.0)).clamp(0.0, 220.0)
            : 0.0;
        final double heading = position.heading >= 0
            ? position.heading % 360.0
            : telemetry.value.headingDegrees;

        if (_debugSpeedKmh != null || _hasNativeHardwareSignal) {
          return;
        }

        _emitTelemetry(
          telemetry.value.copyWith(
            state: evaluateState(
              speedKmh: speedKmh,
              speedCutoffKmh: telemetry.value.speedCutoffKmh,
            ),
            speedKmh: speedKmh < 0 ? 0.0 : speedKmh,
            headingDegrees: heading,
            tripDistanceKm: tripKm,
            tripAverageSpeedKmh: avgKmh,
            tripDurationMinutes: elapsedSec ~/ 60,
            latitude: position.latitude,
            longitude: position.longitude,
            source: 'gps',
          ),
        );
      });
    } catch (_) {
      // Remain fail-closed if GPS is unavailable.
    }
  }

  void dispose() {
    _gpsSub?.cancel();
    telemetry.dispose();
    videoAllowed.dispose();
  }
}
