import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'thai_car_catalog.dart';

/// Selectable centerpiece category/mascot shown on the 3D Launcher compass stage.
enum LauncherCharacter {
  /// Any selected real-world Thailand car model from [ThaiCarCatalog] (default: Chery Q).
  car,
  shibaInu,
  orangeCat,
  panda,
  bunny,

  /// Custom user-picked photo from the device's Photos / Gallery.
  customPhoto,
}

extension LauncherCharacterX on LauncherCharacter {
  bool get isVehicle => this == LauncherCharacter.car;
  bool get isCustomPhoto => this == LauncherCharacter.customPhoto;
  bool get isAnimal =>
      this == LauncherCharacter.shibaInu ||
      this == LauncherCharacter.orangeCat ||
      this == LauncherCharacter.panda ||
      this == LauncherCharacter.bunny;

  String get displayName {
    switch (this) {
      case LauncherCharacter.car:
        return 'รถยนต์';
      case LauncherCharacter.shibaInu:
        return 'น้องชิบะ';
      case LauncherCharacter.orangeCat:
        return 'น้องแมวส้ม';
      case LauncherCharacter.panda:
        return 'น้องแพนด้า';
      case LauncherCharacter.bunny:
        return 'น้องกระต่าย';
      case LauncherCharacter.customPhoto:
        return 'รูปของฉัน';
    }
  }

  String? get petAssetPath {
    switch (this) {
      case LauncherCharacter.shibaInu:
        return 'assets/images/launcher/pet_shiba.png';
      case LauncherCharacter.orangeCat:
        return 'assets/images/launcher/pet_cat.png';
      case LauncherCharacter.panda:
        return 'assets/images/launcher/pet_panda.png';
      case LauncherCharacter.bunny:
        return 'assets/images/launcher/pet_bunny.png';
      case LauncherCharacter.car:
      case LauncherCharacter.customPhoto:
        return null;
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
    this.character = LauncherCharacter.car,
    this.carModelId = ThaiCarCatalog.defaultCarId,
    this.customPhotoPath,
    this.backdrop = LauncherBackdrop.autoDayNight,
    this.carColorValue = 0xFFDDD4C1, // Official Chery Q Creamy Beige default!
    this.glowColorValue = 0xFF34D399,
    this.showWeather = true,
    this.showTripStats = true,
  });

  final LauncherCharacter character;
  final String carModelId;
  final String? customPhotoPath;
  final LauncherBackdrop backdrop;
  final int carColorValue;
  final int glowColorValue;
  final bool showWeather;
  final bool showTripStats;

  ThaiCarModel get carModel => ThaiCarCatalog.byId(carModelId);
  Color get carColor => Color(carColorValue);
  Color get glowColor => Color(glowColorValue);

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
    String? carModelId,
    String? customPhotoPath,
    bool clearCustomPhoto = false,
    LauncherBackdrop? backdrop,
    int? carColorValue,
    int? glowColorValue,
    bool? showWeather,
    bool? showTripStats,
  }) {
    return LauncherConfig(
      character: character ?? this.character,
      carModelId: carModelId ?? this.carModelId,
      customPhotoPath:
          clearCustomPhoto ? null : (customPhotoPath ?? this.customPhotoPath),
      backdrop: backdrop ?? this.backdrop,
      carColorValue: carColorValue ?? this.carColorValue,
      glowColorValue: glowColorValue ?? this.glowColorValue,
      showWeather: showWeather ?? this.showWeather,
      showTripStats: showTripStats ?? this.showTripStats,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'character': character.name,
        'carModelId': carModelId,
        'customPhotoPath': customPhotoPath,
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
      orElse: () => LauncherCharacter.car,
    );
    final LauncherBackdrop backdrop = LauncherBackdrop.values.firstWhere(
      (LauncherBackdrop b) => b.name == bgName,
      orElse: () => LauncherBackdrop.autoDayNight,
    );
    return LauncherConfig(
      character: character,
      carModelId:
          (json['carModelId'] as String?) ?? ThaiCarCatalog.defaultCarId,
      customPhotoPath: json['customPhotoPath'] as String?,
      backdrop: backdrop,
      carColorValue: (json['carColorValue'] as num?)?.toInt() ?? 0xFFDDD4C1,
      glowColorValue: (json['glowColorValue'] as num?)?.toInt() ?? 0xFF34D399,
      showWeather: json['showWeather'] as bool? ?? true,
      showTripStats: json['showTripStats'] as bool? ?? true,
    );
  }
}

/// Persists [LauncherConfig] in SharedPreferences and notifies listeners live.
class LauncherConfigStore {
  static const String _prefsKey = 'gocar_launcher_config_v2';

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
      // Keep default Chery Q config if corrupted.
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
