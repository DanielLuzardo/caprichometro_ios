import Foundation
import Observation

@MainActor
@Observable
final class NearbyCapriceFeedViewModel {
    private(set) var items: [CapriceFeedItem] = []
    private(set) var isLoading = false
    private(set) var isRevealingItems = false
    private(set) var errorMessage: String?
    private(set) var hasLoadedFeed = false
    private(set) var needsLocationSettings = false
    private(set) var totalAvailableCount = 0
    private(set) var canLoadMore = false
    private(set) var nextPageCount = 0

    private let getNearbyCapricesUseCase: GetNearbyCapricesUseCase
    @ObservationIgnored private var loadedUserID: String?
    @ObservationIgnored private var loadedFriendIDs: Set<String>?
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var loadVersion = 0
    @ObservationIgnored private var candidates: [NearbyCapriceCandidate] = []
    @ObservationIgnored private var hydratedItemsByID: [String: CapriceFeedItem] = [:]
    @ObservationIgnored private var attemptedCandidateIDs = Set<String>()
    @ObservationIgnored private var visibleCandidateCount = 0
    @ObservationIgnored private var pageLimit = 20
    @ObservationIgnored private var candidatesAreComplete = false
    @ObservationIgnored private var revealTask: Task<Void, Never>?

    init(getNearbyCapricesUseCase: GetNearbyCapricesUseCase) {
        self.getNearbyCapricesUseCase = getNearbyCapricesUseCase
    }

    func loadIfNeeded(userID: String?, friendIDs: [String] = []) async {
        guard let userID, !userID.isEmpty else {
            reset()
            errorMessage = "Inicia sesión para ver caprichos de General."
            return
        }

        let currentFriendIDs = Set(friendIDs)
        if hasLoadedFeed,
           loadedUserID == userID,
           loadedFriendIDs == currentFriendIDs,
           let loadedAt,
           Date().timeIntervalSince(loadedAt) < 60 {
            return
        }
        if loadedUserID != userID || loadedFriendIDs != currentFriendIDs {
            clearFeed()
            hasLoadedFeed = false
            loadedFriendIDs = nil
            loadedAt = nil
        }
        await load(userID: userID, friendIDs: friendIDs)
    }

    func loadMore() {
        guard canLoadMore, !isRevealingItems else { return }
        pageLimit += 20
        revealCandidates(for: loadVersion)
    }

    func load(userID: String?, friendIDs: [String] = []) async {
        loadVersion += 1
        let currentVersion = loadVersion
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false

        guard let userID, !userID.isEmpty else {
            reset()
            errorMessage = "Inicia sesión para ver caprichos de General."
            return
        }

        let currentFriendIDs = Set(friendIDs)
        let isRefreshingLoadedFeed = hasLoadedFeed
            && loadedUserID == userID
            && loadedFriendIDs == currentFriendIDs
        isLoading = true
        errorMessage = nil
        needsLocationSettings = false
        defer {
            if currentVersion == loadVersion { isLoading = false }
        }

        do {
            try await getNearbyCapricesUseCase.observeCandidates(
                userID: userID,
                excludedAuthorIDs: currentFriendIDs
            ) { [weak self] loadedCandidates, isFromCache, isComplete in
                guard let self, currentVersion == self.loadVersion else { return }

                // En un refresco manual conserva la página visible hasta recibir el lote final.
                if isRefreshingLoadedFeed && !isFromCache && !isComplete {
                    return
                }
                if isRefreshingLoadedFeed && isFromCache {
                    return
                }

                self.applyCandidates(loadedCandidates, isComplete: isComplete)
                if isComplete {
                    self.loadedUserID = userID
                    self.loadedFriendIDs = currentFriendIDs
                    self.loadedAt = Date()
                    self.hasLoadedFeed = true
                }
                self.revealCandidates(for: currentVersion)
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

    private func applyCandidates(
        _ newCandidates: [NearbyCapriceCandidate],
        isComplete: Bool
    ) {
        candidates = newCandidates
        candidatesAreComplete = isComplete
        visibleCandidateCount = min(
            newCandidates.count,
            max(visibleCandidateCount, min(5, newCandidates.count))
        )
        refreshVisibleItems()
        updatePaginationState()
    }

    private func revealCandidates(for version: Int) {
        guard revealTask == nil else { return }
        isRevealingItems = true
        updatePaginationState()
        revealTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if version == self.loadVersion {
                    self.isRevealingItems = false
                    self.revealTask = nil
                    self.updatePaginationState()
                }
            }

            while !Task.isCancelled,
                  version == self.loadVersion,
                  self.hasCandidatesToReveal {
                let batch: [NearbyCapriceCandidate]
                let nextVisibleCount: Int
                if self.visibleCandidateCount == 0 {
                    nextVisibleCount = min(5, min(self.pageLimit, self.candidates.count))
                    batch = Array(self.candidates.prefix(nextVisibleCount))
                } else {
                    let currentVisible = Array(self.candidates.prefix(self.visibleCandidateCount))
                    let missingVisible = currentVisible.filter {
                        !self.attemptedCandidateIDs.contains($0.id)
                    }
                    if !missingVisible.isEmpty {
                        batch = Array(missingVisible.prefix(5))
                        nextVisibleCount = self.visibleCandidateCount
                    } else {
                        nextVisibleCount = min(
                            self.visibleCandidateCount + 5,
                            min(self.pageLimit, self.candidates.count)
                        )
                        batch = Array(self.candidates[self.visibleCandidateCount..<nextVisibleCount])
                    }
                }
                do {
                    let hydratedItems = try await self.getNearbyCapricesUseCase.hydrateCandidates(batch)
                    guard !Task.isCancelled, version == self.loadVersion else { return }
                    self.attemptedCandidateIDs.formUnion(batch.map(\.id))
                    for item in hydratedItems {
                        self.hydratedItemsByID[item.id] = item
                    }
                } catch is CancellationError {
                    return
                } catch {
                    // Los perfiles que fallen se omiten, como en el feed anterior.
                    self.attemptedCandidateIDs.formUnion(batch.map(\.id))
                }

                self.visibleCandidateCount = nextVisibleCount
                self.refreshVisibleItems()
                self.updatePaginationState()
                if self.hasCandidatesToReveal {
                    try? await Task.sleep(nanoseconds: 60_000_000)
                }
            }
        }
    }

    private var hasCandidatesToReveal: Bool {
        let pageEnd = min(pageLimit, candidates.count)
        let visibleItemsNeedHydration = candidates.prefix(visibleCandidateCount).contains {
            !attemptedCandidateIDs.contains($0.id)
        }
        return visibleItemsNeedHydration || visibleCandidateCount < pageEnd
    }

    private func refreshVisibleItems() {
        totalAvailableCount = candidates.count
        items = candidates.prefix(visibleCandidateCount).compactMap {
            hydratedItemsByID[$0.id]
        }
    }

    private func updatePaginationState() {
        totalAvailableCount = candidates.count
        let remainingCount = max(0, candidates.count - visibleCandidateCount)
        canLoadMore = candidatesAreComplete && !isRevealingItems && remainingCount > 0
        nextPageCount = min(20, remainingCount)
    }

    private func clearFeed() {
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false
        candidates = []
        hydratedItemsByID = [:]
        attemptedCandidateIDs = []
        visibleCandidateCount = 0
        pageLimit = 20
        candidatesAreComplete = false
        items = []
        totalAvailableCount = 0
        canLoadMore = false
        nextPageCount = 0
    }

    private func reset() {
        loadVersion += 1
        clearFeed()
        isLoading = false
        errorMessage = nil
        hasLoadedFeed = false
        needsLocationSettings = false
        loadedUserID = nil
        loadedFriendIDs = nil
        loadedAt = nil
    }
}
