import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Selectable centerpiece character shown on the 3D Launcher compass stage.
enum LauncherCharacter {
  sportSedan,
  pickup4x4,
  suvEv,
  supercar,
  shibaInu,
  orangeCat,
  panda,
  bunny,
}

extension LauncherCharacterX on LauncherCharacter {
  bool get isVehicle =>
      this == LauncherCharacter.sportSedan ||
      this == LauncherCharacter.pickup4x4 ||
      this == LauncherCharacter.suvEv ||
      this == LauncherCharacter.supercar;

  bool get isAnimal => !isVehicle;

  String get displayName {
    switch (this) {
      case LauncherCharacter.sportSedan:
        return 'เก๋งสปอร์ต EV';
      case LauncherCharacter.pickup4x4:
        return 'กระบะ 4x4';
      case LauncherCharacter.suvEv:
        return 'รถ SUV';
      case LauncherCharacter.supercar:
        return 'ซูเปอร์คาร์';
      case LauncherCharacter.shibaInu:
        return 'น้องชิบะ';
      case LauncherCharacter.orangeCat:
        return 'น้องแมวส้ม';
      case LauncherCharacter.panda:
        return 'น้องแพนด้า';
      case LauncherCharacter.bunny:
        return 'น้องกระต่าย';
    }
  }

  IconData get icon {
    switch (this) {
      case LauncherCharacter.sportSedan:
        return Icons.directions_car_filled_rounded;
      case LauncherCharacter.pickup4x4:
        return Icons.local_shipping_rounded;
      case LauncherCharacter.suvEv:
        return Icons.airport_shuttle_rounded;
      case LauncherCharacter.supercar:
        return Icons.electric_car_rounded;
      case LauncherCharacter.shibaInu:
      case LauncherCharacter.orangeCat:
      case LauncherCharacter.panda:
      case LauncherCharacter.bunny:
        return Icons.pets_rounded;
    }
  }
}

/// Selectable visual scene / backdrop for the GoCar Launcher.
enum LauncherBackdrop {
  autoDayNight,
  cityDay,
  auroraNight,
  sunsetDrive,
  cyberNeon,
}

extension LauncherBackdropX on LauncherBackdrop {
  String get displayName {
    switch (this) {
      case LauncherBackdrop.autoDayNight:
        return 'ตามธีมแอป';
      case LauncherBackdrop.cityDay:
        return 'เมืองกลางวัน';
      case LauncherBackdrop.auroraNight:
        return 'แสงเหนือกลางคืน';
      case LauncherBackdrop.sunsetDrive:
        return 'ยามเย็น';
      case LauncherBackdrop.cyberNeon:
        return 'ไซเบอร์นีออน';
    }
  }
}

class LauncherConfig {
  const LauncherConfig({
    this.character = LauncherCharacter.pickup4x4,
    this.backdrop = LauncherBackdrop.autoDayNight,
    this.carColorValue = 0xFFF8FAFC,
    this.glowColorValue = 0xFF34D399,
    this.showWeather = true,
    this.showTripStats = true,
  });

  final LauncherCharacter character;
  final LauncherBackdrop backdrop;
  final int carColorValue;
  final int glowColorValue;
  final bool showWeather;
  final bool showTripStats;

  Color get carColor => Color(carColorValue);
  Color get glowColor => Color(glowColorValue);

  static const List<({String name, int value})> carColorPresets =
      <({String name, int value})>[
    (name: 'ขาวมุก', value: 0xFFF8FAFC),
    (name: 'ดำเงา', value: 0xFF1E293B),
    (name: 'น้ำเงิน', value: 0xFF2563EB),
    (name: 'แดงสปอร์ต', value: 0xFFDC2626),
    (name: 'เขียวมิ้นต์', value: 0xFF10B981),
    (name: 'บรอนซ์เงิน', value: 0xFF94A3B8),
  ];

  static const List<({String name, int value})> glowColorPresets =
      <({String name, int value})>[
    (name: 'เขียวมรกต', value: 0xFF34D399),
    (name: 'ฟ้าไซเบอร์', value: 0xFF38BDF8),
    (name: 'ม่วงนีออน', value: 0xFFA855F7),
    (name: 'ส้มซิ่ง', value: 0xFFFB923C),
    (name: 'ชมพูพาสเทล', value: 0xFFF472B6),
    (name: 'ทองอำพัน', value: 0xFFFACC15),
  ];

  LauncherConfig copyWith({
    LauncherCharacter? character,
    LauncherBackdrop? backdrop,
    int? carColorValue,
    int? glowColorValue,
    bool? showWeather,
    bool? showTripStats,
  }) {
    return LauncherConfig(
      character: character ?? this.character,
      backdrop: backdrop ?? this.backdrop,
      carColorValue: carColorValue ?? this.carColorValue,
      glowColorValue: glowColorValue ?? this.glowColorValue,
      showWeather: showWeather ?? this.showWeather,
      showTripStats: showTripStats ?? this.showTripStats,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'character': character.name,
        'backdrop': backdrop.name,
        'carColorValue': carColorValue,
        'glowColorValue': glowColorValue,
        'showWeather': showWeather,
        'showTripStats': showTripStats,
      };

  static LauncherConfig fromJson(Map<String, dynamic> json) {
    final String charName = json['character'] as String? ?? '';
    final String bgName = json['backdrop'] as String? ?? '';
    final LauncherCharacter character = LauncherCharacter.values.firstWhere(
      (LauncherCharacter c) => c.name == charName,
      orElse: () => LauncherCharacter.pickup4x4,
    );
    final LauncherBackdrop backdrop = LauncherBackdrop.values.firstWhere(
      (LauncherBackdrop b) => b.name == bgName,
      orElse: () => LauncherBackdrop.autoDayNight,
    );
    return LauncherConfig(
      character: character,
      backdrop: backdrop,
      carColorValue: (json['carColorValue'] as num?)?.toInt() ?? 0xFFF8FAFC,
      glowColorValue: (json['glowColorValue'] as num?)?.toInt() ?? 0xFF34D399,
      showWeather: json['showWeather'] as bool? ?? true,
      showTripStats: json['showTripStats'] as bool? ?? true,
    );
  }
}

/// Persists [LauncherConfig] in SharedPreferences and notifies listeners live.
class LauncherConfigStore {
  static const String _prefsKey = 'gocar_launcher_config_v1';

  final ValueNotifier<LauncherConfig> config =
      ValueNotifier<LauncherConfig>(const LauncherConfig());

  SharedPreferences? _prefs;

  Future<void> load([SharedPreferences? preferences]) async {
    _prefs = preferences ?? await SharedPreferences.getInstance();
    final String? raw = _prefs?.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      return;
    }
    try {
      final Map<String, dynamic> decoded =
          jsonDecode(raw) as Map<String, dynamic>;
      config.value = LauncherConfig.fromJson(decoded);
    } catch (_) {
      // Keep default config if corrupted.
    }
  }

  Future<void> update(LauncherConfig next) async {
    config.value = next;
    try {
      final SharedPreferences prefs =
          _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }

  void dispose() {
    config.dispose();
  }
}
