import CoreLocation
import Foundation

@MainActor
final class CoreLocationLocationRepository: NSObject, DeviceLocationRepository {
    private struct CachedLocation {
        let value: ApproximateLocation
        let timestamp: Date
    }

    private let manager = CLLocationManager()
    private var authorizationContinuation: CheckedContinuation<Void, Error>?
    private var locationContinuation: CheckedContinuation<ApproximateLocation, Error>?
    private var cachedLocation: CachedLocation?
    private var inFlightLocationRequest: Task<ApproximateLocation, Error>?
    private var locationRequestGeneration = 0

    private let cachedLocationMaximumAge: TimeInterval = 10 * 60
    private let maximumAcceptedAccuracy: CLLocationAccuracy = 20_000

    var authorizationStatus: DeviceLocationAuthorizationStatus {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            .authorized
        case .notDetermined:
            .notDetermined
        case .denied, .restricted:
            .denied
        @unknown default:
            .denied
        }
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    }

    func clearSessionCache() {
        locationRequestGeneration += 1
        cachedLocation = nil

        let locationRequest = locationContinuation
        locationContinuation = nil
        locationRequest?.resume(throwing: CancellationError())

        let authorizationRequest = authorizationContinuation
        authorizationContinuation = nil
        authorizationRequest?.resume(throwing: CancellationError())

        inFlightLocationRequest?.cancel()
        inFlightLocationRequest = nil
    }

    func currentApproximateLocation() async throws -> ApproximateLocation {
        if let inFlightLocationRequest {
            return try await inFlightLocationRequest.value
        }

        let requestGeneration = locationRequestGeneration
        let request = Task<ApproximateLocation, Error> { @MainActor [weak self] in
            guard let self else { throw CancellationError() }
            defer {
                if self.locationRequestGeneration == requestGeneration {
                    self.inFlightLocationRequest = nil
                }
            }
            return try await self.requestApproximateLocation()
        }
        inFlightLocationRequest = request
        return try await request.value
    }

    private func requestApproximateLocation() async throws -> ApproximateLocation {
        guard CLLocationManager.locationServicesEnabled() else {
            throw DeviceLocationError.locationUnavailable
        }
        guard authorizationContinuation == nil, locationContinuation == nil else {
            throw DeviceLocationError.requestInProgress
        }

        switch manager.authorizationStatus {
        case .notDetermined:
            try await requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            break
        case .denied, .restricted:
            throw DeviceLocationError.permissionDenied
        @unknown default:
            throw DeviceLocationError.permissionDenied
        }

        try Task.checkCancellation()

        if let cachedLocation,
           isFresh(cachedLocation.timestamp, relativeTo: Date()) {
            return cachedLocation.value
        }

        if let lastKnownLocation = manager.location,
           let cached = approximateLocation(from: lastKnownLocation, now: Date()) {
            cachedLocation = cached
            return cached.value
        }

        return try await withCheckedThrowingContinuation { continuation in
            locationContinuation = continuation
            manager.requestLocation()
        }
    }

    private func requestWhenInUseAuthorization() async throws {
        try await withCheckedThrowingContinuation { continuation in
            authorizationContinuation = continuation
            manager.requestWhenInUseAuthorization()
        }
    }

    private func approximateLocation(
        from location: CLLocation,
        now: Date
    ) -> CachedLocation? {
        let age = now.timeIntervalSince(location.timestamp)
        guard age >= 0,
              age < cachedLocationMaximumAge,
              location.horizontalAccuracy >= 0,
              location.horizontalAccuracy <= maximumAcceptedAccuracy,
              let value = try? ApproximateLocation(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
              ) else {
            return nil
        }

        return CachedLocation(value: value, timestamp: location.timestamp)
    }

    private func isFresh(_ timestamp: Date, relativeTo now: Date) -> Bool {
        let age = now.timeIntervalSince(timestamp)
        return age >= 0 && age < cachedLocationMaximumAge
    }
}

extension CoreLocationLocationRepository: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard let continuation = authorizationContinuation else { return }

        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            authorizationContinuation = nil
            continuation.resume()
        case .denied, .restricted:
            authorizationContinuation = nil
            continuation.resume(throwing: DeviceLocationError.permissionDenied)
        case .notDetermined:
            break
        @unknown default:
            authorizationContinuation = nil
            continuation.resume(throwing: DeviceLocationError.permissionDenied)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let continuation = locationContinuation else { return }
        locationContinuation = nil

        guard let location = locations.last,
              location.horizontalAccuracy >= 0,
              Date().timeIntervalSince(location.timestamp) < 60,
              location.horizontalAccuracy <= maximumAcceptedAccuracy else {
            continuation.resume(throwing: DeviceLocationError.locationUnavailable)
            return
        }

        do {
            let approximateLocation = try ApproximateLocation(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            )
            cachedLocation = CachedLocation(
                value: approximateLocation,
                timestamp: location.timestamp
            )
            continuation.resume(returning: approximateLocation)
        } catch {
            continuation.resume(throwing: DeviceLocationError.invalidLocation)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard let continuation = locationContinuation else { return }
        locationContinuation = nil
        continuation.resume(throwing: DeviceLocationError.locationUnavailable)
    }
}

@MainActor
final class CoreLocationPlaceNameRepository: ApproximatePlaceNameRepository {
    private let geocoder = CLGeocoder()
    private var cachedNames: [ApproximateLocation: String] = [:]
    private var locationsWithoutNames = Set<ApproximateLocation>()
    private var cacheGeneration = 0

    func clearCache() {
        cacheGeneration += 1
        cachedNames.removeAll()
        locationsWithoutNames.removeAll()
        geocoder.cancelGeocode()
    }

    func placeName(for location: ApproximateLocation) async throws -> String? {
        if let cachedName = cachedNames[location] { return cachedName }
        if locationsWithoutNames.contains(location) { return nil }
        let requestGeneration = cacheGeneration

        let coordinate = CLLocation(latitude: location.latitude, longitude: location.longitude)
        let placemarks = try await geocoder.reverseGeocodeLocation(coordinate)
        try Task.checkCancellation()
        guard requestGeneration == cacheGeneration else {
            throw CancellationError()
        }

        guard let placemark = placemarks.first else {
            locationsWithoutNames.insert(location)
            return nil
        }

        let candidateName = placemark.locality ?? placemark.subAdministrativeArea
        guard let name = candidateName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            locationsWithoutNames.insert(location)
            return nil
        }

        cachedNames[location] = name
        return name
    }
}
