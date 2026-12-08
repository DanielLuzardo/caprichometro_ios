import Foundation
import Observation

@MainActor
@Observable
final class NearbyCapriceFeedViewModel {
    private(set) var items: [CapriceFeedItem] = []
    private(set) var isLoading = false
    private(set) var isLoadingNextPage = false
    private(set) var isRevealingItems = false
    private(set) var errorMessage: String?
    private(set) var hasLoadedFeed = false
    private(set) var needsLocationSettings = false

    private let getNearbyCapricesUseCase: GetNearbyCapricesUseCase
    private let reportCapriceUseCase: ReportCapriceUseCase?
    @ObservationIgnored private var activeUserID: String?
    @ObservationIgnored private var loadedUserID: String?
    @ObservationIgnored private var loadedFriendIDs: Set<String>?
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var loadVersion = 0
    @ObservationIgnored private var candidates: [NearbyCapriceCandidate] = []
    @ObservationIgnored private var hydratedItemsByID: [String: CapriceFeedItem] = [:]
    @ObservationIgnored private var attemptedCandidateIDs = Set<String>()
    @ObservationIgnored private var visibleCandidateCount = 0
    @ObservationIgnored private var pageLimit = 10
    @ObservationIgnored private var candidatesAreComplete = false
    @ObservationIgnored private var nextPageRequest: NearbyCapricePageRequest?
    @ObservationIgnored private var shouldLoadNextPageWhenInitialPageArrives = false
    @ObservationIgnored private var revealTask: Task<Void, Never>?
    @ObservationIgnored private var nextPageTask: Task<Void, Never>?
    @ObservationIgnored private var reportedCapriceIDs = Set<String>()
    @ObservationIgnored private var blockedAuthorIDs = Set<String>()
    @ObservationIgnored private var syncedReportedUserID: String?
    @ObservationIgnored private var reportedIDsTask: Task<Void, Never>?

    private let pageSize = 10
    private let prefetchThreshold = 5

    init(
        getNearbyCapricesUseCase: GetNearbyCapricesUseCase,
        reportCapriceUseCase: ReportCapriceUseCase? = nil
    ) {
        self.getNearbyCapricesUseCase = getNearbyCapricesUseCase
        self.reportCapriceUseCase = reportCapriceUseCase
    }

    func loadIfNeeded(userID: String?, friendIDs: [String] = []) async {
        guard let userID, !userID.isEmpty else {
            reset()
            errorMessage = "Inicia sesión para ver caprichos de General."
            return
        }

        // Changes such as blocking a friend invalidate the cached feed.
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

    func excludeAuthors(_ authorIDs: Set<String>) {
        guard blockedAuthorIDs != authorIDs else { return }
        blockedAuthorIDs = authorIDs
        loadVersion += 1
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false
        nextPageTask?.cancel()
        nextPageTask = nil
        isLoadingNextPage = false
        nextPageRequest = nil
        candidates.removeAll { authorIDs.contains($0.caprice.userID) }
        hydratedItemsByID = hydratedItemsByID.filter {
            !authorIDs.contains($0.value.author.id)
        }
        attemptedCandidateIDs.formIntersection(Set(candidates.map(\.id)))
        visibleCandidateCount = min(visibleCandidateCount, candidates.count)
        loadedAt = nil
        refreshVisibleItems()
    }

    func loadNextPageIfNeeded(appearingCapriceID: String) {
        guard let index = candidates.firstIndex(where: { $0.caprice.id == appearingCapriceID }) else {
            return
        }

        let visibleLimit = min(pageLimit, candidates.count)
        guard index >= max(0, visibleLimit - prefetchThreshold) else { return }

        if candidates.count > pageLimit {
            advancePageIfAvailable()
            return
        }

        guard !candidatesAreComplete else { return }
        guard nextPageRequest != nil else {
            shouldLoadNextPageWhenInitialPageArrives = true
            return
        }
        requestNextPage()
    }

    func load(userID: String?, friendIDs: [String] = []) async {
        loadVersion += 1
        let currentVersion = loadVersion
        nextPageTask?.cancel()
        nextPageTask = nil
        isLoadingNextPage = false
        nextPageRequest = nil
        shouldLoadNextPageWhenInitialPageArrives = false
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false

        guard let userID, !userID.isEmpty else {
            reset()
            errorMessage = "Inicia sesión para ver caprichos de General."
            return
        }

        let currentFriendIDs = Set(friendIDs)
        activeUserID = userID
        ensureReportedCapriceIDsLoaded(for: userID)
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
            try await getNearbyCapricesUseCase.observeCandidates(userID: userID) {
                [weak self] loadedCandidates, isFromCache, isComplete, nextPageRequest in
                guard let self, currentVersion == self.loadVersion else { return }

                if isRefreshingLoadedFeed && isFromCache {
                    return
                }

                self.applyCandidates(loadedCandidates, isComplete: isComplete)
                self.nextPageRequest = nextPageRequest
                if !isFromCache {
                    self.loadedUserID = userID
                    self.loadedFriendIDs = currentFriendIDs
                    self.loadedAt = Date()
                    self.hasLoadedFeed = true
                    let shouldPrefetch = self.shouldLoadNextPageWhenInitialPageArrives
                    self.shouldLoadNextPageWhenInitialPageArrives = false
                    if shouldPrefetch, nextPageRequest != nil {
                        self.requestNextPage()
                    }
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
        candidates = newCandidates.filter {
            !blockedAuthorIDs.contains($0.caprice.userID)
        }
        candidatesAreComplete = isComplete
        visibleCandidateCount = min(
            candidates.count,
            max(visibleCandidateCount, min(5, candidates.count))
        )
        refreshVisibleItems()
    }

    private func revealCandidates(for version: Int) {
        guard revealTask == nil else { return }
        isRevealingItems = true
        revealTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if version == self.loadVersion {
                    self.isRevealingItems = false
                    self.revealTask = nil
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
                    let hydratedItems = try await self.getNearbyCapricesUseCase.hydrateCandidates(
                        batch,
                        for: self.activeUserID
                    )
                    guard !Task.isCancelled, version == self.loadVersion else { return }
                    self.attemptedCandidateIDs.formUnion(batch.map(\.id))
                    for item in hydratedItems where !self.blockedAuthorIDs.contains(item.author.id) {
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

    func removeReportedCapriceLocally(_ capriceID: String) {
        guard !capriceID.isEmpty else { return }
        reportedCapriceIDs.insert(capriceID)
        removeCapriceLocally(capriceID)
    }

    func updateCapriceLocally(_ caprice: Caprice) {
        guard let candidateIndex = candidates.firstIndex(where: { $0.id == caprice.id }) else { return }
        let distance = candidates[candidateIndex].distanceMeters
        candidates[candidateIndex] = NearbyCapriceCandidate(
            caprice: caprice,
            distanceMeters: distance
        )
        if let item = hydratedItemsByID[caprice.id] {
            hydratedItemsByID[caprice.id] = CapriceFeedItem(
                caprice: caprice,
                author: item.author,
                canOpenAuthorProfile: item.canOpenAuthorProfile,
                approximateDistanceMeters: item.approximateDistanceMeters
            )
        }
        refreshVisibleItems()
    }

    func removeCapriceLocally(_ capriceID: String) {
        guard !capriceID.isEmpty else { return }
        candidates.removeAll { $0.id == capriceID }
        hydratedItemsByID.removeValue(forKey: capriceID)
        attemptedCandidateIDs.remove(capriceID)
        visibleCandidateCount = min(visibleCandidateCount, candidates.count)
        refreshVisibleItems()
    }

    private func ensureReportedCapriceIDsLoaded(for userID: String) {
        guard let reportCapriceUseCase,
              syncedReportedUserID != userID else { return }
        reportedIDsTask?.cancel()
        reportedCapriceIDs = reportCapriceUseCase.cachedReportedCapriceIDs(for: userID)
        syncedReportedUserID = userID
        reportedIDsTask = Task { @MainActor [weak self] in
            let remoteIDs = await reportCapriceUseCase.loadReportedCapriceIDs(for: userID)
            guard let self,
                  !Task.isCancelled,
                  self.activeUserID == userID else { return }
            let newIDs = remoteIDs.subtracting(self.reportedCapriceIDs)
            self.reportedCapriceIDs.formUnion(remoteIDs)
            for id in newIDs {
                self.removeReportedCapriceLocally(id)
            }
            self.reportedIDsTask = nil
        }
    }

    private func refreshVisibleItems() {
        items = candidates.prefix(visibleCandidateCount).compactMap { candidate in
            guard !reportedCapriceIDs.contains(candidate.id),
                  !blockedAuthorIDs.contains(candidate.caprice.userID) else { return nil }
            return hydratedItemsByID[candidate.id]
        }
    }

    private func advancePageIfAvailable() {
        guard pageLimit < candidates.count else { return }
        pageLimit += pageSize
        revealCandidates(for: loadVersion)
    }

    private func requestNextPage() {
        guard !isLoadingNextPage,
              nextPageTask == nil,
              let pageRequest = nextPageRequest else {
            return
        }

        nextPageTask = Task { @MainActor [weak self] in
            await self?.loadNextPage(after: pageRequest)
        }
    }

    private func loadNextPage(after pageRequest: NearbyCapricePageRequest) async {
        let currentVersion = loadVersion
        isLoadingNextPage = true
        errorMessage = nil
        defer {
            if currentVersion == loadVersion {
                isLoadingNextPage = false
                nextPageTask = nil
            }
        }

        do {
            let page = try await getNearbyCapricesUseCase.loadNextCandidates(
                userID: pageRequest.viewerUserID,
                pageRequest: pageRequest
            )
            try Task.checkCancellation()
            guard currentVersion == loadVersion else { return }

            var candidatesByID = Dictionary(
                uniqueKeysWithValues: candidates.map { ($0.id, $0) }
            )
            for candidate in page.candidates where !blockedAuthorIDs.contains(candidate.caprice.userID) {
                candidatesByID[candidate.id] = candidate
            }
            candidates = candidatesByID.values.sorted { left, right in
                if left.distanceMeters != right.distanceMeters {
                    return left.distanceMeters < right.distanceMeters
                }
                if left.caprice.timestamp != right.caprice.timestamp {
                    return left.caprice.timestamp > right.caprice.timestamp
                }
                return left.caprice.id < right.caprice.id
            }
            nextPageRequest = page.nextPageRequest
            candidatesAreComplete = page.isComplete
            if !page.candidates.isEmpty {
                pageLimit += pageSize
            }
            revealCandidates(for: currentVersion)
        } catch is CancellationError {
            // A cancelled page request is not presented as an error.
        } catch {
            guard currentVersion == loadVersion, !Task.isCancelled else { return }
            let nsError = error as NSError
            print("[NearbyCapriceFeed] next page \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            errorMessage = "No se pudieron cargar más caprichos de General. Inténtalo de nuevo."
        }
    }

    private func clearFeed() {
        nextPageTask?.cancel()
        nextPageTask = nil
        isLoadingNextPage = false
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false
        candidates = []
        hydratedItemsByID = [:]
        attemptedCandidateIDs = []
        visibleCandidateCount = 0
        pageLimit = 10
        candidatesAreComplete = false
        nextPageRequest = nil
        shouldLoadNextPageWhenInitialPageArrives = false
        items = []
    }

    private func reset() {
        reportedIDsTask?.cancel()
        reportedIDsTask = nil
        reportedCapriceIDs = []
        blockedAuthorIDs = []
        syncedReportedUserID = nil
        loadVersion += 1
        activeUserID = nil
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
