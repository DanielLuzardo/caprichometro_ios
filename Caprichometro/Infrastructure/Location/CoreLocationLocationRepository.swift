import CoreLocation
import Foundation

@MainActor
final class CoreLocationLocationRepository: NSObject, DeviceLocationRepository {
    private struct CachedLocation {
        let value: ApproximateLocation
        let timestamp: Date
        let lifetime: TimeInterval
    }

    private let manager = CLLocationManager()
    private var authorizationContinuation: CheckedContinuation<Void, Error>?
    private var locationContinuation: CheckedContinuation<ApproximateLocation, Error>?
    private var cachedLocation: CachedLocation?
    private var fallbackLocation: ApproximateLocation?
    private var locationTimeoutTask: Task<Void, Never>?
    private var inFlightLocationRequest: Task<ApproximateLocation, Error>?
    private var locationRequestGeneration = 0

    private let cachedLocationMaximumAge: TimeInterval = 10 * 60
    private let fallbackLocationMaximumAge: TimeInterval = 2 * 60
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
        fallbackLocation = nil
        locationTimeoutTask?.cancel()
        locationTimeoutTask = nil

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
           isFresh(cachedLocation, relativeTo: Date()) {
            return cachedLocation.value
        }

        if let lastKnownLocation = manager.location,
           let cached = approximateLocation(from: lastKnownLocation, now: Date(), requiresFreshness: true) {
            cachedLocation = cached
            return cached.value
        }

        fallbackLocation = manager.location.flatMap {
            approximateLocation(from: $0, now: Date(), requiresFreshness: false)?.value
        } ?? cachedLocation?.value

        return try await withCheckedThrowingContinuation { continuation in
            locationContinuation = continuation
            locationTimeoutTask = Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(for: .seconds(5))
                } catch {
                    return
                }
                self?.finishLocationRequest(with: .failure(DeviceLocationError.locationUnavailable))
            }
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
        now: Date,
        requiresFreshness: Bool
    ) -> CachedLocation? {
        let age = now.timeIntervalSince(location.timestamp)
        guard (!requiresFreshness || (age >= 0 && age < cachedLocationMaximumAge)),
              location.horizontalAccuracy >= 0,
              location.horizontalAccuracy <= maximumAcceptedAccuracy,
              let value = try? ApproximateLocation(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
              ) else {
            return nil
        }

        return CachedLocation(
            value: value,
            timestamp: location.timestamp,
            lifetime: cachedLocationMaximumAge
        )
    }

    private func isFresh(_ location: CachedLocation, relativeTo now: Date) -> Bool {
        let age = now.timeIntervalSince(location.timestamp)
        return age >= 0 && age < location.lifetime
    }

    private func finishLocationRequest(with result: Result<ApproximateLocation, Error>) {
        guard let continuation = locationContinuation else { return }
        locationContinuation = nil
        locationTimeoutTask?.cancel()
        locationTimeoutTask = nil
        defer { fallbackLocation = nil }

        if case .failure = result, let fallbackLocation {
            cachedLocation = CachedLocation(
                value: fallbackLocation,
                timestamp: Date(),
                lifetime: fallbackLocationMaximumAge
            )
            continuation.resume(returning: fallbackLocation)
        } else {
            continuation.resume(with: result)
        }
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
        guard locationContinuation != nil else { return }

        guard let location = locations.last,
              location.horizontalAccuracy >= 0,
              Date().timeIntervalSince(location.timestamp) < 60,
              location.horizontalAccuracy <= maximumAcceptedAccuracy else {
            finishLocationRequest(with: .failure(DeviceLocationError.locationUnavailable))
            return
        }

        do {
            let approximateLocation = try ApproximateLocation(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            )
            cachedLocation = CachedLocation(
                value: approximateLocation,
                timestamp: location.timestamp,
                lifetime: cachedLocationMaximumAge
            )
            finishLocationRequest(with: .success(approximateLocation))
        } catch {
            finishLocationRequest(with: .failure(DeviceLocationError.invalidLocation))
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finishLocationRequest(with: .failure(DeviceLocationError.locationUnavailable))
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
