import Foundation
import Observation

@MainActor
@Observable
final class ApproximatePlaceNameViewModel {
    private(set) var placeName: String?
    private(set) var isLoading = false

    private let useCase: GetApproximatePlaceNameUseCase
    @ObservationIgnored private var loadedCellID: String?
    @ObservationIgnored private var loadVersion = 0

    init(useCase: GetApproximatePlaceNameUseCase) {
        self.useCase = useCase
    }

    func load(nearbyCell: String?) async {
        guard let nearbyCell, !nearbyCell.isEmpty else {
            loadVersion += 1
            loadedCellID = nil
            placeName = nil
            isLoading = false
            return
        }
        guard loadedCellID != nearbyCell else { return }

        loadVersion += 1
        let currentVersion = loadVersion
        isLoading = true
        defer {
            if currentVersion == loadVersion { isLoading = false }
        }

        do {
            let result = try await useCase.execute(nearbyCell: nearbyCell)
            try Task.checkCancellation()
            guard currentVersion == loadVersion else { return }
            placeName = result
            loadedCellID = nearbyCell
        } catch is CancellationError {
            // A cancelled detail request does not show an error.
        } catch {
            guard currentVersion == loadVersion, !Task.isCancelled else { return }
            placeName = nil
            loadedCellID = nearbyCell
        }
    }
}
