import CarPlay
import MapKit

/// Builds an official Apple CarPlay `CPPointOfInterestTemplate` for EV Charging stations.
///
/// Note: Apple CarPlay grants one primary entitlement per app bundle.
/// Use this template when building a CarPlay EV Charging target with the
/// `com.apple.developer.carplay-charging` entitlement in `Runner.entitlements`.
@available(iOS 14.0, *)
enum EvCarPlayTemplateBuilder {
    static func buildTemplate(from rawStations: [[String: Any]]) -> CPPointOfInterestTemplate {
        let pois: [CPPointOfInterest] = rawStations.prefix(12).compactMap { dict in
            guard let lat = dict["latitude"] as? Double,
                  let lng = dict["longitude"] as? Double else {
                return nil
            }

            let name = dict["name"] as? String ?? "EV Station"
            let operatorName = dict["operator"] as? String ?? ""
            let connectors = dict["connectors"] as? String ?? "CCS2 / Type 2"
            let maxKw = dict["maxPowerKw"] as? Int ?? 0

            let placemark = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng))
            let mapItem = MKMapItem(placemark: placemark)
            mapItem.name = name

            let summary = maxKw > 0 ? "\(maxKw) kW • \(connectors)" : connectors
            let poi = CPPointOfInterest(
                location: mapItem,
                title: name,
                subtitle: operatorName,
                summary: summary,
                detailTitle: name,
                detailSubtitle: operatorName,
                detailSummary: summary,
                pinImage: UIImage(systemName: "bolt.car.fill")
            )

            poi.primaryButton = CPTextButton(title: "นำทาง", textStyle: .confirm) { _ in
                mapItem.openInMaps(launchOptions: [
                    MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
                ])
            }
            return poi
        }

        return CPPointOfInterestTemplate(
            title: "จุดชาร์จ EV ใกล้เคียง",
            pointsOfInterest: pois,
            selectedIndex: NSNotFound
        )
    }
}
