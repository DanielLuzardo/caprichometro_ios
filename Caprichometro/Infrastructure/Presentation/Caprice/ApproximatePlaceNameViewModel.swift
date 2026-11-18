import Foundation
import Observation

@MainActor
@Observable
final class ApproximatePlaceNameViewModel {
    private(set) var placeName: String?
    private(set) var isLoading = false
    private(set) var approximateDistanceMeters: Double?

    private let useCase: GetApproximatePlaceNameUseCase
    private let locationRepository: any DeviceLocationRepository
    @ObservationIgnored private var loadedCellID: String?
    @ObservationIgnored private var loadVersion = 0

    init(
        useCase: GetApproximatePlaceNameUseCase,
        locationRepository: any DeviceLocationRepository
    ) {
        self.useCase = useCase
        self.locationRepository = locationRepository
    }

    func load(cellID: String?) async {
        guard let cellID, !cellID.isEmpty else {
            loadVersion += 1
            loadedCellID = nil
            placeName = nil
            approximateDistanceMeters = nil
            isLoading = false
            return
        }
        loadVersion += 1
        let currentVersion = loadVersion
        let shouldLoadPlaceName = loadedCellID != cellID
        if shouldLoadPlaceName { isLoading = true }
        defer {
            if shouldLoadPlaceName, currentVersion == loadVersion { isLoading = false }
        }

        if locationRepository.authorizationStatus == .authorized {
            do {
                let location = try await locationRepository.currentApproximateLocation()
                try Task.checkCancellation()
                guard currentVersion == loadVersion else { return }
                approximateDistanceMeters = NearbyCellGrid.distanceInMeters(
                    from: location,
                    toCellID: cellID
                )
            } catch is CancellationError {
                return
            } catch {
                guard currentVersion == loadVersion, !Task.isCancelled else { return }
                approximateDistanceMeters = nil
            }
        } else {
            approximateDistanceMeters = nil
        }

        guard shouldLoadPlaceName else { return }
        do {
            placeName = try await useCase.execute(cellID: cellID)
            try Task.checkCancellation()
            guard currentVersion == loadVersion else { return }
            loadedCellID = cellID
        } catch is CancellationError {
            // A cancelled detail request does not show an error.
        } catch {
            guard currentVersion == loadVersion, !Task.isCancelled else { return }
            placeName = nil
            loadedCellID = cellID
        }
    }
}
