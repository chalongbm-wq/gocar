import 'package:flutter/material.dart';

/// Visual body silhouette used by [LauncherCharacterPainter] so every Thai car
/// model matches its real-world proportions and styling.
enum CarBodyStyle {
  /// Bespoke Chery Q EV compact crossover silhouette (floating Q C-pillar,
  /// oval LEDs, flush handles, black aero wheels).
  cheryQ,

  /// Compact EV & Eco hatchbacks (Dolphin, ORA Good Cat, MG4, Swift, Yaris HB).
  evHatchback,

  /// Sleek sedans & fastback EVs (Seal, Model 3, Civic, Camry, Yaris ATIV).
  sportSedan,

  /// Modern crossovers & EV SUVs (Atto 3, Sealion 7, Corolla Cross, HR-V, Model Y).
  compactSuv,

  /// Rugged boxy SUVs / 4x4s (JAECOO 6, Chery V23, TANK 300, Jimny, Fortuner).
  boxyOffroad,

  /// Double-cab 4x4 pickup trucks (Hilux Revo, D-Max, Ranger, Triton).
  pickup4x4,

  /// Luxury & family MPVs (Alphard, Zeekr 009, Maxus 9, Staria, BYD M6).
  luxuryMpv,

  /// Performance coupes & roadsters (Cyberster, Mustang, Taycan, Supercar).
  supercar,
}

extension CarBodyStyleX on CarBodyStyle {
  /// Photorealistic 3D studio transparent PNG asset for this vehicle silhouette.
  String get assetPath {
    switch (this) {
      case CarBodyStyle.cheryQ:
        return 'assets/images/launcher/car_chery_q.png';
      case CarBodyStyle.evHatchback:
        return 'assets/images/launcher/car_hatchback.png';
      case CarBodyStyle.sportSedan:
        return 'assets/images/launcher/car_sedan.png';
      case CarBodyStyle.compactSuv:
        return 'assets/images/launcher/car_suv.png';
      case CarBodyStyle.boxyOffroad:
        return 'assets/images/launcher/car_boxy.png';
      case CarBodyStyle.pickup4x4:
        return 'assets/images/launcher/car_pickup.png';
      case CarBodyStyle.luxuryMpv:
        return 'assets/images/launcher/car_mpv.png';
      case CarBodyStyle.supercar:
        return 'assets/images/launcher/car_supercar.png';
    }
  }

  /// Natural base paint color of the rendered 3D PNG (used to skip color tinting
  /// when the natural authentic studio finish is selected).
  int get naturalPaintColorValue =>
      this == CarBodyStyle.cheryQ ? 0xFFDDD4C1 : 0xFFF1F3F5;
}

class ThaiCarModel {
  const ThaiCarModel({
    required this.id,
    required this.brand,
    required this.model,
    required this.bodyStyle,
    required this.powertrain,
    required this.defaultColorValue,
    this.badgeText,
  });

  final String id;
  final String brand;
  final String model;
  final CarBodyStyle bodyStyle;

  /// 'EV', 'HEV', 'PHEV', or 'ICE'
  final String powertrain;
  final int defaultColorValue;
  final String? badgeText;

  String get fullName => '$brand $model';
}

/// Complete catalog of popular car brands & models sold in Thailand (20+ brands, 85+ models),
/// featuring Chery Q as the #1 default vehicle.
class ThaiCarCatalog {
  ThaiCarCatalog._();

  static const String defaultCarId = 'chery_q';

  /// Curated paint swatches led by all 5 official Chery Q Thailand colors!
  static const List<({String name, int value})> paintColorPresets =
      <({String name, int value})>[
    (name: 'Creamy Beige', value: 0xFFDDD4C1),
    (name: 'Pearl White', value: 0xFFF1F3F5),
    (name: 'Lavender', value: 0xFF9D8CB5),
    (name: 'Coral Peach', value: 0xFFF49B8E),
    (name: 'Sky Blue', value: 0xFF7AAFD1),
    (name: 'ดำเงา', value: 0xFF1E293B),
    (name: 'เทาควันบุหรี่', value: 0xFF64748B),
    (name: 'บรอนซ์เงิน', value: 0xFFCBD5E1),
    (name: 'น้ำเงินสปอร์ต', value: 0xFF2563EB),
    (name: 'แดงสปอร์ต', value: 0xFFDC2626),
    (name: 'เขียวมรกต', value: 0xFF10B981),
    (name: 'เหลืองซิ่ง', value: 0xFFEAB308),
  ];

  static const List<ThaiCarModel> models = <ThaiCarModel>[
    // --- Chery / OMODA & JAECOO ---
    ThaiCarModel(
      id: 'chery_q',
      brand: 'Chery',
      model: 'Q',
      bodyStyle: CarBodyStyle.cheryQ,
      powertrain: 'EV',
      defaultColorValue: 0xFFDDD4C1,
      badgeText: 'CHERY',
    ),
    ThaiCarModel(
      id: 'chery_v23',
      brand: 'Chery',
      model: 'V23',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'EV',
      defaultColorValue: 0xFFCBD5E1,
      badgeText: 'CHERY',
    ),
    ThaiCarModel(
      id: 'chery_tiggo8',
      brand: 'Chery',
      model: 'Tiggo 8 Pro / CSH',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'PHEV',
      defaultColorValue: 0xFF1E293B,
      badgeText: 'CHERY',
    ),
    ThaiCarModel(
      id: 'chery_tiggo_cross',
      brand: 'Chery',
      model: 'Tiggo Cross',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFF1F3F5,
      badgeText: 'CHERY',
    ),
    ThaiCarModel(
      id: 'omoda_c5_ev',
      brand: 'OMODA & JAECOO',
      model: 'OMODA C5 EV',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF7AAFD1,
      badgeText: 'OMODA',
    ),
    ThaiCarModel(
      id: 'jaecoo_6_ev',
      brand: 'OMODA & JAECOO',
      model: 'JAECOO 6 EV',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'EV',
      defaultColorValue: 0xFF10B981,
      badgeText: 'JAECOO',
    ),
    ThaiCarModel(
      id: 'jaecoo_7_shs',
      brand: 'OMODA & JAECOO',
      model: 'JAECOO 7 SHS',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'PHEV',
      defaultColorValue: 0xFFF1F3F5,
      badgeText: 'JAECOO',
    ),

    // --- BYD ---
    ThaiCarModel(
      id: 'byd_dolphin',
      brand: 'BYD',
      model: 'Dolphin',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFFDDD4C1,
      badgeText: 'BYD',
    ),
    ThaiCarModel(
      id: 'byd_atto3',
      brand: 'BYD',
      model: 'ATTO 3',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF7AAFD1,
      badgeText: 'BYD',
    ),
    ThaiCarModel(
      id: 'byd_seal',
      brand: 'BYD',
      model: 'Seal',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'EV',
      defaultColorValue: 0xFF2563EB,
      badgeText: 'BYD',
    ),
    ThaiCarModel(
      id: 'byd_sealion6',
      brand: 'BYD',
      model: 'Sealion 6 DM-i',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'PHEV',
      defaultColorValue: 0xFFF1F3F5,
      badgeText: 'BYD',
    ),
    ThaiCarModel(
      id: 'byd_sealion7',
      brand: 'BYD',
      model: 'Sealion 7',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF1E293B,
      badgeText: 'BYD',
    ),
    ThaiCarModel(
      id: 'byd_m6',
      brand: 'BYD',
      model: 'M6',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
      badgeText: 'BYD',
    ),

    // --- Toyota ---
    ThaiCarModel(
      id: 'toyota_yaris_ativ',
      brand: 'Toyota',
      model: 'Yaris ATIV',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'ICE',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'toyota_yaris_hb',
      brand: 'Toyota',
      model: 'Yaris Hatchback',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'ICE',
      defaultColorValue: 0xFFDC2626,
    ),
    ThaiCarModel(
      id: 'toyota_yaris_cross',
      brand: 'Toyota',
      model: 'Yaris Cross',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'toyota_corolla_cross',
      brand: 'Toyota',
      model: 'Corolla Cross',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFF64748B,
    ),
    ThaiCarModel(
      id: 'toyota_camry',
      brand: 'Toyota',
      model: 'Camry HEV',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'HEV',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'toyota_hilux_revo',
      brand: 'Toyota',
      model: 'Hilux Revo / GR',
      bodyStyle: CarBodyStyle.pickup4x4,
      powertrain: 'ICE',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'toyota_fortuner',
      brand: 'Toyota',
      model: 'Fortuner Legender',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'ICE',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'toyota_alphard',
      brand: 'Toyota',
      model: 'Alphard / Vellfire',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'HEV',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'toyota_bz4x',
      brand: 'Toyota',
      model: 'bZ4X',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFCBD5E1,
    ),

    // --- Honda ---
    ThaiCarModel(
      id: 'honda_city',
      brand: 'Honda',
      model: 'City e:HEV',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'HEV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'honda_city_hb',
      brand: 'Honda',
      model: 'City Hatchback',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'HEV',
      defaultColorValue: 0xFFDC2626,
    ),
    ThaiCarModel(
      id: 'honda_civic',
      brand: 'Honda',
      model: 'Civic e:HEV / RS',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'HEV',
      defaultColorValue: 0xFF64748B,
    ),
    ThaiCarModel(
      id: 'honda_hrv',
      brand: 'Honda',
      model: 'HR-V e:HEV',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'honda_crv',
      brand: 'Honda',
      model: 'CR-V e:HEV',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFF2563EB,
    ),
    ThaiCarModel(
      id: 'honda_en1',
      brand: 'Honda',
      model: 'e:N1',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
    ),

    // --- Isuzu ---
    ThaiCarModel(
      id: 'isuzu_dmax',
      brand: 'Isuzu',
      model: 'D-Max / V-Cross',
      bodyStyle: CarBodyStyle.pickup4x4,
      powertrain: 'ICE',
      defaultColorValue: 0xFFCBD5E1,
    ),
    ThaiCarModel(
      id: 'isuzu_mux',
      brand: 'Isuzu',
      model: 'MU-X',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'ICE',
      defaultColorValue: 0xFFF1F3F5,
    ),

    // --- MG ---
    ThaiCarModel(
      id: 'mg_4',
      brand: 'MG',
      model: 'MG4 Electric',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFF2563EB,
    ),
    ThaiCarModel(
      id: 'mg_3',
      brand: 'MG',
      model: 'MG3 Hybrid+',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'HEV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'mg_zs_ev',
      brand: 'MG',
      model: 'MG ZS EV / S5 EV',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFDC2626,
    ),
    ThaiCarModel(
      id: 'mg_maxus9',
      brand: 'MG',
      model: 'Maxus 9',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'EV',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'mg_cyberster',
      brand: 'MG',
      model: 'Cyberster',
      bodyStyle: CarBodyStyle.supercar,
      powertrain: 'EV',
      defaultColorValue: 0xFFDC2626,
    ),
    ThaiCarModel(
      id: 'mg_im6',
      brand: 'MG',
      model: 'IM6',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF7AAFD1,
    ),

    // --- GWM (ORA / HAVAL / TANK) ---
    ThaiCarModel(
      id: 'gwm_ora_good_cat',
      brand: 'GWM',
      model: 'ORA Good Cat',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFFDDD4C1,
    ),
    ThaiCarModel(
      id: 'gwm_ora_07',
      brand: 'GWM',
      model: 'ORA 07',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'EV',
      defaultColorValue: 0xFF9D8CB5,
    ),
    ThaiCarModel(
      id: 'gwm_haval_h6',
      brand: 'GWM',
      model: 'HAVAL H6',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'gwm_haval_jolion',
      brand: 'GWM',
      model: 'HAVAL Jolion',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFF64748B,
    ),
    ThaiCarModel(
      id: 'gwm_tank_300',
      brand: 'GWM',
      model: 'TANK 300',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'HEV',
      defaultColorValue: 0xFFEAB308,
    ),
    ThaiCarModel(
      id: 'gwm_tank_500',
      brand: 'GWM',
      model: 'TANK 500',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'HEV',
      defaultColorValue: 0xFF1E293B,
    ),

    // --- AION / GAC ---
    ThaiCarModel(
      id: 'aion_y_plus',
      brand: 'AION',
      model: 'Y Plus',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF10B981,
    ),
    ThaiCarModel(
      id: 'aion_ut',
      brand: 'AION',
      model: 'UT',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFF7AAFD1,
    ),
    ThaiCarModel(
      id: 'aion_es',
      brand: 'AION',
      model: 'ES',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'aion_hyptec_ht',
      brand: 'AION',
      model: 'Hyptec HT',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF1E293B,
    ),

    // --- DEEPAL / CHANGAN ---
    ThaiCarModel(
      id: 'deepal_s07',
      brand: 'DEEPAL',
      model: 'S07',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFEAB308,
    ),
    ThaiCarModel(
      id: 'deepal_l07',
      brand: 'DEEPAL',
      model: 'L07',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'EV',
      defaultColorValue: 0xFF10B981,
    ),
    ThaiCarModel(
      id: 'deepal_lumin',
      brand: 'DEEPAL',
      model: 'Lumin',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFFF49B8E,
    ),
    ThaiCarModel(
      id: 'avatr_11',
      brand: 'DEEPAL',
      model: 'AVATR 11',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF10B981,
    ),

    // --- NETA ---
    ThaiCarModel(
      id: 'neta_vii',
      brand: 'NETA',
      model: 'V-II',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFF7AAFD1,
    ),
    ThaiCarModel(
      id: 'neta_x',
      brand: 'NETA',
      model: 'X',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
    ),

    // --- Tesla ---
    ThaiCarModel(
      id: 'tesla_model3',
      brand: 'Tesla',
      model: 'Model 3',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'tesla_modely',
      brand: 'Tesla',
      model: 'Model Y',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF64748B,
    ),

    // --- Ford ---
    ThaiCarModel(
      id: 'ford_ranger',
      brand: 'Ford',
      model: 'Ranger / Wildtrak',
      bodyStyle: CarBodyStyle.pickup4x4,
      powertrain: 'ICE',
      defaultColorValue: 0xFFEAB308,
    ),
    ThaiCarModel(
      id: 'ford_raptor',
      brand: 'Ford',
      model: 'Ranger Raptor',
      bodyStyle: CarBodyStyle.pickup4x4,
      powertrain: 'ICE',
      defaultColorValue: 0xFFDC2626,
    ),
    ThaiCarModel(
      id: 'ford_everest',
      brand: 'Ford',
      model: 'Everest',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'ICE',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'ford_mustang',
      brand: 'Ford',
      model: 'Mustang',
      bodyStyle: CarBodyStyle.supercar,
      powertrain: 'ICE',
      defaultColorValue: 0xFF2563EB,
    ),

    // --- Mitsubishi ---
    ThaiCarModel(
      id: 'mitsu_triton',
      brand: 'Mitsubishi',
      model: 'Triton',
      bodyStyle: CarBodyStyle.pickup4x4,
      powertrain: 'ICE',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'mitsu_pajero',
      brand: 'Mitsubishi',
      model: 'Pajero Sport',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'ICE',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'mitsu_xpander',
      brand: 'Mitsubishi',
      model: 'Xpander HEV',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'mitsu_xforce',
      brand: 'Mitsubishi',
      model: 'Xforce HEV',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFEAB308,
    ),

    // --- Mazda ---
    ThaiCarModel(
      id: 'mazda_2',
      brand: 'Mazda',
      model: 'Mazda2',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'ICE',
      defaultColorValue: 0xFFDC2626,
    ),
    ThaiCarModel(
      id: 'mazda_3',
      brand: 'Mazda',
      model: 'Mazda3',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'ICE',
      defaultColorValue: 0xFFDC2626,
    ),
    ThaiCarModel(
      id: 'mazda_cx30',
      brand: 'Mazda',
      model: 'CX-30',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'ICE',
      defaultColorValue: 0xFF64748B,
    ),
    ThaiCarModel(
      id: 'mazda_cx5',
      brand: 'Mazda',
      model: 'CX-5',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'ICE',
      defaultColorValue: 0xFFDC2626,
    ),

    // --- Nissan ---
    ThaiCarModel(
      id: 'nissan_kicks',
      brand: 'Nissan',
      model: 'Kicks e-POWER',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFDC2626,
    ),
    ThaiCarModel(
      id: 'nissan_almera',
      brand: 'Nissan',
      model: 'Almera',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'ICE',
      defaultColorValue: 0xFF2563EB,
    ),
    ThaiCarModel(
      id: 'nissan_navara',
      brand: 'Nissan',
      model: 'Navara',
      bodyStyle: CarBodyStyle.pickup4x4,
      powertrain: 'ICE',
      defaultColorValue: 0xFF64748B,
    ),
    ThaiCarModel(
      id: 'nissan_serena',
      brand: 'Nissan',
      model: 'Serena e-POWER',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFF1F3F5,
    ),

    // --- Suzuki ---
    ThaiCarModel(
      id: 'suzuki_swift',
      brand: 'Suzuki',
      model: 'Swift',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'ICE',
      defaultColorValue: 0xFF2563EB,
    ),
    ThaiCarModel(
      id: 'suzuki_jimny',
      brand: 'Suzuki',
      model: 'Jimny',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'ICE',
      defaultColorValue: 0xFFDDD4C1,
    ),
    ThaiCarModel(
      id: 'suzuki_xl7',
      brand: 'Suzuki',
      model: 'XL7 Hybrid',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'HEV',
      defaultColorValue: 0xFFDDD4C1,
    ),

    // --- Hyundai & Kia ---
    ThaiCarModel(
      id: 'hyundai_ioniq5',
      brand: 'Hyundai',
      model: 'IONIQ 5',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFFCBD5E1,
    ),
    ThaiCarModel(
      id: 'hyundai_ioniq6',
      brand: 'Hyundai',
      model: 'IONIQ 6',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'EV',
      defaultColorValue: 0xFF64748B,
    ),
    ThaiCarModel(
      id: 'hyundai_staria',
      brand: 'Hyundai',
      model: 'Staria',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'ICE',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'kia_ev5',
      brand: 'Kia',
      model: 'EV5',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'EV',
      defaultColorValue: 0xFF7AAFD1,
    ),
    ThaiCarModel(
      id: 'kia_ev9',
      brand: 'Kia',
      model: 'EV9',
      bodyStyle: CarBodyStyle.boxyOffroad,
      powertrain: 'EV',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'kia_carnival',
      brand: 'Kia',
      model: 'Carnival',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'ICE',
      defaultColorValue: 0xFFF1F3F5,
    ),

    // --- Volvo / Zeekr / XPENG / Geely / Wuling / Riddara ---
    ThaiCarModel(
      id: 'volvo_ex30',
      brand: 'Volvo',
      model: 'EX30',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF7AAFD1,
    ),
    ThaiCarModel(
      id: 'volvo_ex40',
      brand: 'Volvo',
      model: 'EX40 / EC40',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'zeekr_x',
      brand: 'Zeekr',
      model: 'X',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFDDD4C1,
    ),
    ThaiCarModel(
      id: 'zeekr_009',
      brand: 'Zeekr',
      model: '009',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'EV',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'xpeng_g6',
      brand: 'XPENG',
      model: 'G6',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'xpeng_x9',
      brand: 'XPENG',
      model: 'X9',
      bodyStyle: CarBodyStyle.luxuryMpv,
      powertrain: 'EV',
      defaultColorValue: 0xFFCBD5E1,
    ),
    ThaiCarModel(
      id: 'geely_ex5',
      brand: 'Geely',
      model: 'EX5',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF7AAFD1,
    ),
    ThaiCarModel(
      id: 'wuling_binguo',
      brand: 'Wuling',
      model: 'Binguo EV',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFFDDD4C1,
    ),
    ThaiCarModel(
      id: 'wuling_air_ev',
      brand: 'Wuling',
      model: 'Air EV',
      bodyStyle: CarBodyStyle.evHatchback,
      powertrain: 'EV',
      defaultColorValue: 0xFFF49B8E,
    ),
    ThaiCarModel(
      id: 'riddara_rd6',
      brand: 'Riddara',
      model: 'RD6 EV',
      bodyStyle: CarBodyStyle.pickup4x4,
      powertrain: 'EV',
      defaultColorValue: 0xFF10B981,
    ),

    // --- Mercedes-Benz / BMW / Porsche ---
    ThaiCarModel(
      id: 'benz_c_class',
      brand: 'Mercedes-Benz',
      model: 'C-Class / E-Class',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'PHEV',
      defaultColorValue: 0xFF1E293B,
    ),
    ThaiCarModel(
      id: 'benz_glc',
      brand: 'Mercedes-Benz',
      model: 'GLC / EQE SUV',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFCBD5E1,
    ),
    ThaiCarModel(
      id: 'bmw_series3',
      brand: 'BMW',
      model: 'Series 3 / i5',
      bodyStyle: CarBodyStyle.sportSedan,
      powertrain: 'EV',
      defaultColorValue: 0xFF2563EB,
    ),
    ThaiCarModel(
      id: 'bmw_ix3',
      brand: 'BMW',
      model: 'X1 / iX3',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'porsche_taycan',
      brand: 'Porsche',
      model: 'Taycan',
      bodyStyle: CarBodyStyle.supercar,
      powertrain: 'EV',
      defaultColorValue: 0xFFF1F3F5,
    ),
    ThaiCarModel(
      id: 'porsche_cayenne',
      brand: 'Porsche',
      model: 'Cayenne / Macan EV',
      bodyStyle: CarBodyStyle.compactSuv,
      powertrain: 'EV',
      defaultColorValue: 0xFF64748B,
    ),
  ];

  /// Ordered unique list of all brands available in Thailand.
  static List<String> get brands {
    final List<String> seen = <String>[];
    for (final ThaiCarModel m in models) {
      if (!seen.contains(m.brand)) {
        seen.add(m.brand);
      }
    }
    return seen;
  }

  /// Resolves a [ThaiCarModel] by [id], defaulting to **Chery Q**.
  static ThaiCarModel byId(String? id) {
    if (id == null || id.isEmpty) {
      return models.first;
    }
    return models.firstWhere(
      (ThaiCarModel m) => m.id == id,
      orElse: () => models.first,
    );
  }

  /// Filters models by brand (optional) and free-text query (brand/model/powertrain).
  static List<ThaiCarModel> search({String? brand, String query = ''}) {
    final String q = query.trim().toLowerCase();
    return models.where((ThaiCarModel m) {
      if (brand != null && brand.isNotEmpty && m.brand != brand) {
        return false;
      }
      if (q.isEmpty) {
        return true;
      }
      return m.brand.toLowerCase().contains(q) ||
          m.model.toLowerCase().contains(q) ||
          m.fullName.toLowerCase().contains(q) ||
          m.powertrain.toLowerCase().contains(q);
    }).toList(growable: false);
  }

  /// Accent color for powertrain badge (`EV`, `HEV`, `PHEV`, `ICE`).
  static Color powertrainColor(String powertrain) {
    switch (powertrain) {
      case 'EV':
        return const Color(0xFF10B981);
      case 'PHEV':
        return const Color(0xFF0284C7);
      case 'HEV':
        return const Color(0xFF6366F1);
      default:
        return const Color(0xFF64748B);
    }
  }
}
