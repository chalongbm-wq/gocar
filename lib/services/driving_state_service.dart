import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

/// Safety state used to gate Parked-Only features (e.g., video playback,
/// detailed settings, long lists) in compliance with CarPlay & Android Auto rules.
enum DrivingSafetyState {
  /// Vehicle confirmed stationary (Gear P or GPS speed < 3 km/h).
  parked,

  /// Vehicle is moving (Gear D/R or GPS speed >= 3 km/h). Video MUST be locked.
  moving,

  /// Sensor state not yet confirmed — fail-closed (treated as NOT parked).
  unknown,
}

class DrivingTelemetry {
  const DrivingTelemetry({
    required this.state,
    required this.speedKmh,
    required this.source,
  });

  final DrivingSafetyState state;
  final double speedKmh;
  final String source;

  /// Fail-closed check: only returns true when explicitly confirmed parked.
  bool get isParked => state == DrivingSafetyState.parked;
}

/// Monitors vehicle parked/moving status via:
/// 1. Native car hardware bridge (`com.gocar.app/car_hardware`) when connected
/// 2. GPS speed stream (`geolocator`) fallback
/// 3. Debug-only simulator override (strictly disabled in release builds)
class DrivingStateService {
  static const MethodChannel _hardwareChannel =
      MethodChannel('com.gocar.app/car_hardware');

  /// Threshold in km/h above which the vehicle is considered moving.
  static const double movingThresholdKmh = 3.0;

  final ValueNotifier<DrivingTelemetry> telemetry =
      ValueNotifier<DrivingTelemetry>(
    const DrivingTelemetry(
      state: DrivingSafetyState.unknown,
      speedKmh: 0.0,
      source: 'fail_closed',
    ),
  );

  StreamSubscription<Position>? _gpsSub;
  bool? _debugParkedOverride;
  bool _hasNativeHardwareSignal = false;

  Future<void> initialize() async {
    _hardwareChannel.setMethodCallHandler(_handleHardwareCall);
    await _startGpsFallback();
  }

  /// Pure evaluation helper (unit-testable) implementing the fail-closed rule.
  static DrivingSafetyState evaluateState({
    required double? speedKmh,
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
    return speedKmh < movingThresholdKmh
        ? DrivingSafetyState.parked
        : DrivingSafetyState.moving;
  }

  /// Debug-only toggle so developers can test Parked (P) vs Moving (D)
  /// lockout behavior on an emulator or desk device. Ignored in release builds.
  void setDebugParkedOverride(bool? parked) {
    if (!kDebugMode) {
      return;
    }
    _debugParkedOverride = parked;
    if (parked != null) {
      telemetry.value = DrivingTelemetry(
        state: parked ? DrivingSafetyState.parked : DrivingSafetyState.moving,
        speedKmh: parked ? 0.0 : 45.0,
        source: 'debug_simulator',
      );
    } else {
      telemetry.value = const DrivingTelemetry(
        state: DrivingSafetyState.unknown,
        speedKmh: 0.0,
        source: 'fail_closed',
      );
    }
  }

  Future<dynamic> _handleHardwareCall(MethodCall call) async {
    if (call.method == 'onCarDrivingStateChanged' &&
        call.arguments is Map<dynamic, dynamic>) {
      final Map<dynamic, dynamic> map = call.arguments as Map<dynamic, dynamic>;
      final bool? parked = map['isParked'] as bool?;
      final double speedKmh = (map['speedKmh'] as num?)?.toDouble() ?? 0.0;

      _hasNativeHardwareSignal = true;
      if (_debugParkedOverride != null) {
        return true;
      }

      telemetry.value = DrivingTelemetry(
        state: evaluateState(speedKmh: speedKmh, nativeIsParked: parked),
        speedKmh: speedKmh,
        source: 'car_hardware',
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
          distanceFilter: 3,
        ),
      ).listen((Position position) {
        if (_debugParkedOverride != null || _hasNativeHardwareSignal) {
          return;
        }
        final double speedKmh =
            position.speed >= 0 ? position.speed * 3.6 : -1.0;
        telemetry.value = DrivingTelemetry(
          state: evaluateState(speedKmh: speedKmh),
          speedKmh: speedKmh < 0 ? 0.0 : speedKmh,
          source: 'gps',
        );
      });
    } catch (_) {
      // Remain fail-closed if GPS is unavailable.
    }
  }

  void dispose() {
    _gpsSub?.cancel();
    telemetry.dispose();
  }
}
