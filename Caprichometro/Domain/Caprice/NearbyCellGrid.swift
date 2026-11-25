import Foundation

enum NearbyCellGrid {
    static let cellSizeDegrees = 0.05

    static func nearbyCellIDs(around location: ApproximateLocation) -> [String] {
        let centerLatitude = min(3599, Int(floor((location.latitude + 90) / cellSizeDegrees)))
        let longitudeCellCount = Int(360 / cellSizeDegrees)
        let centerLongitude = Int(floor((location.longitude + 180) / cellSizeDegrees))

        return (-2...2).flatMap { latitudeOffset in
            (-2...2).compactMap { longitudeOffset -> String? in
                let latitudeIndex = centerLatitude + latitudeOffset
                guard (0..<3600).contains(latitudeIndex) else { return nil }
                let rawLongitudeIndex = centerLongitude + longitudeOffset
                let longitudeIndex = ((rawLongitudeIndex % longitudeCellCount) + longitudeCellCount)
                    % longitudeCellCount
                return "v1_\(latitudeIndex)_\(longitudeIndex)"
            }
        }
    }

    static func cellID(for location: ApproximateLocation) -> String {
        let latitudeIndex = min(3599, Int(floor((location.latitude + 90) / cellSizeDegrees)))
        let rawLongitudeIndex = Int(floor((location.longitude + 180) / cellSizeDegrees))
        let longitudeCellCount = Int(360 / cellSizeDegrees)
        let longitudeIndex = ((rawLongitudeIndex % longitudeCellCount) + longitudeCellCount) % longitudeCellCount
        return "v1_\(latitudeIndex)_\(longitudeIndex)"
    }

    static func centerLocation(for cellID: String) -> ApproximateLocation? {
        let components = cellID.split(separator: "_")
        guard components.count == 3,
              components[0] == "v1",
              let latitudeIndex = Int(components[1]), (0..<3600).contains(latitudeIndex),
              let longitudeIndex = Int(components[2]), (0..<7200).contains(longitudeIndex),
              let cellCenter = try? ApproximateLocation(
                latitude: Double(latitudeIndex) * cellSizeDegrees - 90 + cellSizeDegrees / 2,
                longitude: Double(longitudeIndex) * cellSizeDegrees - 180 + cellSizeDegrees / 2
              ) else {
            return nil
        }
        return cellCenter
    }

    static func distanceInMeters(from location: ApproximateLocation, toCellID cellID: String) -> Double? {
        guard let cellCenter = centerLocation(for: cellID) else { return nil }

        let earthRadiusMeters = 6_371_000.0
        let latitudeDelta = (cellCenter.latitude - location.latitude) * .pi / 180
        let longitudeDelta = (cellCenter.longitude - location.longitude) * .pi / 180
        let startLatitude = location.latitude * .pi / 180
        let endLatitude = cellCenter.latitude * .pi / 180

        let haversine = pow(sin(latitudeDelta / 2), 2)
            + cos(startLatitude) * cos(endLatitude) * pow(sin(longitudeDelta / 2), 2)
        return 2 * earthRadiusMeters * asin(min(1, sqrt(haversine)))
    }

    static func approximateDistanceLabel(_ meters: Double) -> String {
        guard meters >= 2_500 else { return "En tu zona" }
        let approximateKilometers = max(5, Int((meters / 5_000).rounded()) * 5)
        return "Aprox. \(approximateKilometers) km"
    }
}
