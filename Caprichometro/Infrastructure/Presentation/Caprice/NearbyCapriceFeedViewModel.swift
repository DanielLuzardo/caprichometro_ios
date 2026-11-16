import Foundation
import Observation

@MainActor
@Observable
final class NearbyCapriceFeedViewModel {
    private(set) var items: [CapriceFeedItem] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var hasLoadedFeed = false
    private(set) var needsLocationSettings = false

    private let getNearbyCapricesUseCase: GetNearbyCapricesUseCase
    @ObservationIgnored private var loadedUserID: String?
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var loadVersion = 0

    init(getNearbyCapricesUseCase: GetNearbyCapricesUseCase) {
        self.getNearbyCapricesUseCase = getNearbyCapricesUseCase
    }

    func loadIfNeeded(userID: String?) async {
        guard let userID, !userID.isEmpty else {
            reset()
            errorMessage = "Inicia sesión para ver caprichos de General."
            return
        }

        if hasLoadedFeed,
           loadedUserID == userID,
           let loadedAt,
           Date().timeIntervalSince(loadedAt) < 60 {
            return
        }
        if loadedUserID != userID {
            items = []
            hasLoadedFeed = false
            loadedAt = nil
        }
        await load(userID: userID)
    }

    func load(userID: String?) async {
        loadVersion += 1
        let currentVersion = loadVersion

        guard let userID, !userID.isEmpty else {
            reset()
            errorMessage = "Inicia sesión para ver caprichos de General."
            return
        }

        isLoading = true
        errorMessage = nil
        needsLocationSettings = false
        defer {
            if currentVersion == loadVersion { isLoading = false }
        }

        do {
            try await getNearbyCapricesUseCase.observeProgressiveFeed(userID: userID) { [weak self] loadedItems, isComplete in
                guard let self, currentVersion == self.loadVersion else { return }
                self.items = loadedItems
                if isComplete {
                    self.loadedUserID = userID
                    self.loadedAt = Date()
                    self.hasLoadedFeed = true
                }
            }
            try Task.checkCancellation()
            guard currentVersion == loadVersion else { return }
        } catch is CancellationError {
            // A cancelled request is not shown as an error.
        } catch DeviceLocationError.permissionDenied {
            guard currentVersion == loadVersion, !Task.isCancelled else { return }
            errorMessage = "Permite la ubicación mientras usas la app para ordenar caprichos por distancia."
            needsLocationSettings = true
            hasLoadedFeed = false
        } catch {
            guard currentVersion == loadVersion, !Task.isCancelled else { return }
            let nsError = error as NSError
            print("[NearbyCapriceFeed] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            errorMessage = "No se pudieron cargar los caprichos de General. Inténtalo de nuevo."
            hasLoadedFeed = false
        }
    }

    private func reset() {
        loadVersion += 1
        items = []
        isLoading = false
        errorMessage = nil
        hasLoadedFeed = false
        needsLocationSettings = false
        loadedUserID = nil
        loadedAt = nil
    }
}
