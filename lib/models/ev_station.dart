import 'dart:math' as math;

/// Represents an EV charging station POI shared across Phone UI,
/// Android Auto (`PlaceListMapTemplate`), and Apple CarPlay (`CPPointOfInterestTemplate`).
class EvStation {
  const EvStation({
    required this.id,
    required this.name,
    required this.operatorName,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.connectors,
    this.maxPowerKw,
    this.distanceKm,
  });

  final String id;
  final String name;
  final String operatorName;
  final String address;
  final double latitude;
  final double longitude;
  final List<String> connectors;
  final int? maxPowerKw;
  final double? distanceKm;

  bool get isFastCharger => (maxPowerKw ?? 0) >= 50;

  EvStation withDistanceFrom(double originLat, double originLng) {
    return EvStation(
      id: id,
      name: name,
      operatorName: operatorName,
      address: address,
      latitude: latitude,
      longitude: longitude,
      connectors: connectors,
      maxPowerKw: maxPowerKw,
      distanceKm: distanceKmBetween(originLat, originLng, latitude, longitude),
    );
  }

  /// Serializes this station for native CarPlay / Android Auto POI templates.
  Map<String, dynamic> toCarPayload() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'operator': operatorName,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
      'connectors': connectors.join(', '),
      'maxPowerKw': maxPowerKw ?? 0,
      'distanceKm': distanceKm ?? 0.0,
    };
  }

  /// Great-circle distance in kilometers (Haversine formula).
  static double distanceKmBetween(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const double earthRadiusKm = 6371.0;
    final double dLat = _degToRad(lat2 - lat1);
    final double dLng = _degToRad(lng2 - lng1);

    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);
}
