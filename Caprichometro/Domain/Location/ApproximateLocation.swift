import Foundation

struct ApproximateLocation: Hashable, Sendable {
    let latitude: Double
    let longitude: Double

    init(latitude: Double, longitude: Double) throws {
        guard latitude.isFinite, (-90...90).contains(latitude),
              longitude.isFinite, (-180...180).contains(longitude) else {
            throw DeviceLocationError.invalidLocation
        }
        self.latitude = latitude
        self.longitude = longitude
    }
}

enum DeviceLocationError: Error, Equatable {
    case permissionDenied
    case locationUnavailable
    case requestInProgress
    case invalidLocation
}

enum DeviceLocationAuthorizationStatus: Equatable {
    case notDetermined
    case authorized
    case denied
}

@MainActor
protocol DeviceLocationRepository: AnyObject {
    var authorizationStatus: DeviceLocationAuthorizationStatus { get }
    func currentApproximateLocation() async throws -> ApproximateLocation
}

extension DeviceLocationRepository {
    var authorizationStatus: DeviceLocationAuthorizationStatus { .notDetermined }
}

@MainActor
protocol ApproximatePlaceNameRepository: AnyObject {
    func placeName(for location: ApproximateLocation) async throws -> String?
}
