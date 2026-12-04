//
//  CapriceFeedViewModel.swift
//  Caprichometro
//
//  Created by Danii on 02/11/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class CapriceFeedViewModel {
    private(set) var items: [CapriceFeedItem] = []
    private(set) var isLoading = false
    private(set) var isRevealingItems = false
    private(set) var errorMessage: String?
    private(set) var hasLoadedFeed = false
    private(set) var initialFeedReadyUserID: String?
    private(set) var shouldShowLocationPermissionBanner = false
    private(set) var locationAuthorizationStatus: DeviceLocationAuthorizationStatus = .notDetermined
    var currentUserID: String? { currentUserIDProvider() }
    var hasSettledInitialLoadForCurrentUser: Bool {
        guard let userID = currentUserID, !userID.isEmpty else { return false }
        return initialFeedReadyUserID == userID
    }

    @ObservationIgnored private var loadedUserID: String?
    @ObservationIgnored private var loadedFriendIDs: [String] = []
    @ObservationIgnored private var loadedFriendProfiles: [UserProfile] = []
    @ObservationIgnored private var requestedFriendIDs: [String] = []
    @ObservationIgnored private var requestedFriendProfiles: [UserProfile]?
    @ObservationIgnored private var allItems: [CapriceFeedItem] = []
    @ObservationIgnored private var visibleItemCount = 0
    @ObservationIgnored private var pageLimit = 10
    @ObservationIgnored private var shouldLoadNextPageWhenFeedCompletes = false
    @ObservationIgnored private var revealTask: Task<Void, Never>?
    @ObservationIgnored private var viewerLocation: ApproximateLocation?
    @ObservationIgnored private var viewerLocationUserID: String?
    @ObservationIgnored private var promptedLocationUserID: String?
    @ObservationIgnored private var syncedLocationCells: [String: String] = [:]
    @ObservationIgnored private var isRefreshingFriendsLocation = false
    @ObservationIgnored private var reportedCapriceIDs = Set<String>()
    @ObservationIgnored private var syncedReportedUserID: String?
    @ObservationIgnored private var reportedIDsTask: Task<Void, Never>?

    private let pageSize = 10
    private let prefetchThreshold = 5
    private let maximumFeedCount = 200
    private let cachedViewerLocationLifetime: TimeInterval = 24 * 60 * 60

    private let getFriendsCapricesUseCase: GetFriendsCapricesUseCase
    private let reportCapriceUseCase: ReportCapriceUseCase?
    private let locationRepository: any DeviceLocationRepository
    private let userProfileRepository: any UserProfileRepository
    private let currentUserIDProvider: @MainActor () -> String?

    @ObservationIgnored
    private var loadVersion = 0

    init(
        getFriendsCapricesUseCase: GetFriendsCapricesUseCase,
        reportCapriceUseCase: ReportCapriceUseCase? = nil,
        locationRepository: any DeviceLocationRepository,
        userProfileRepository: any UserProfileRepository,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.getFriendsCapricesUseCase = getFriendsCapricesUseCase
        self.reportCapriceUseCase = reportCapriceUseCase
        self.locationRepository = locationRepository
        self.userProfileRepository = userProfileRepository
        self.currentUserIDProvider = currentUserIDProvider
    }

    func prepareFriendsLocationIfNeeded() async {
        guard let userID = currentUserIDProvider(), !userID.isEmpty else { return }
        locationAuthorizationStatus = locationRepository.authorizationStatus

        switch locationAuthorizationStatus {
        case .authorized:
            await refreshFriendsLocation(requestPermissionIfNeeded: false)
        case .denied:
            promptedLocationUserID = userID
            shouldShowLocationPermissionBanner = true
            clearCachedViewerLocation(for: userID)
            applyViewerLocation(nil)
        case .notDetermined:
            guard promptedLocationUserID != userID else { return }
            promptedLocationUserID = userID
            await refreshFriendsLocation(requestPermissionIfNeeded: true)
        }
    }

    func refreshFriendsLocationOnForeground() async {
        locationAuthorizationStatus = locationRepository.authorizationStatus
        switch locationAuthorizationStatus {
        case .authorized:
            await refreshFriendsLocation(requestPermissionIfNeeded: false)
        case .denied:
            if currentUserIDProvider() != nil {
                shouldShowLocationPermissionBanner = true
                clearCachedViewerLocation(for: currentUserIDProvider())
                applyViewerLocation(nil)
            }
        case .notDetermined:
            await prepareFriendsLocationIfNeeded()
        }
    }

    func requestFriendsLocationPermission() async {
        locationAuthorizationStatus = locationRepository.authorizationStatus
        guard locationAuthorizationStatus == .notDetermined else { return }
        await refreshFriendsLocation(requestPermissionIfNeeded: true)
    }

    func loadIfNeeded(friendIDs: [String] = []) async {
        await loadIfNeeded(friendIDs: friendIDs, friendProfiles: nil)
    }

    func loadIfNeeded(friends: [UserProfile]) async {
        let friends = friends.sorted { $0.id < $1.id }
        await loadIfNeeded(
            friendIDs: friends.map(\.id),
            friendProfiles: friends
        )
    }

    private func loadIfNeeded(
        friendIDs: [String],
        friendProfiles: [UserProfile]?
    ) async {
        let friendIDs = Array(Set(friendIDs)).sorted()
        if initialFeedReadyUserID != currentUserIDProvider() {
            initialFeedReadyUserID = nil
        }
        if let loadedUserID, loadedUserID != currentUserIDProvider() {
            applyViewerLocation(nil)
        }
        requestedFriendIDs = friendIDs
        requestedFriendProfiles = friendProfiles
        let friendProfilesChanged = friendProfiles.map { $0 != loadedFriendProfiles } ?? false
        if hasLoadedFeed,
           loadedUserID == currentUserIDProvider(),
           loadedFriendIDs == friendIDs,
           !friendProfilesChanged {
            return
        }
        if loadedUserID != currentUserIDProvider() || loadedFriendIDs != friendIDs {
            clearFeed()
            hasLoadedFeed = false
        } else if loadedFriendIDs != friendIDs {
            let currentFriendIDs = Set(friendIDs)
            items.removeAll { !currentFriendIDs.contains($0.author.id) }
            hasLoadedFeed = false
        }
        await load()
    }

    func removeItems(byAuthorIDs authorIDs: Set<String>) {
        allItems.removeAll { authorIDs.contains($0.author.id) }
        items.removeAll { authorIDs.contains($0.author.id) }
    }

    func loadNextPageIfNeeded(appearingCapriceID: String) {
        guard let index = allItems.firstIndex(where: { $0.id == appearingCapriceID }),
              index >= max(0, pageLimit - prefetchThreshold),
              pageLimit < maximumFeedCount else {
            return
        }

        guard hasLoadedFeed else {
            shouldLoadNextPageWhenFeedCompletes = true
            return
        }

        advancePageIfAvailable()
    }

    // El refresco manual y Reintentar siempre vuelven a consultar.
    func load() async {
        loadVersion += 1
        let currentVersion = loadVersion
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false

        let friendIDs = requestedFriendIDs
        let friendProfiles = requestedFriendProfiles
        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            initialFeedReadyUserID = nil
            loadedUserID = nil
            loadedFriendIDs = []
            loadedFriendProfiles = []
            hasLoadedFeed = false
            resetReportedCapriceIDs()
            clearFeed()
            isLoading = false
            errorMessage = "Inicia sesión para ver los caprichos."
            return
        }

        if initialFeedReadyUserID != userID {
            initialFeedReadyUserID = nil
        }

        if loadedUserID != userID {
            clearFeed()
            hasLoadedFeed = false
        }
        ensureReportedCapriceIDsLoaded(for: userID)
        let isRefreshingLoadedFeed = hasLoadedFeed
        isLoading = true
        errorMessage = nil

        defer {
            if currentVersion == loadVersion { isLoading = false }
        }

        do {
            let onUpdate: @MainActor ([CapriceFeedItem], Bool) async -> Void = {
                [weak self] loadedItems, isComplete in
                    guard let self,
                          currentVersion == self.loadVersion,
                          self.currentUserIDProvider() == userID else {
                        return
                    }

                    // Durante el refresco conserva la lista actual hasta completar la ronda.
                    guard !isRefreshingLoadedFeed || isComplete else { return }
                    let visibleItems = loadedItems.filter {
                        !self.reportedCapriceIDs.contains($0.id)
                    }
                    self.allItems = self.addingDistances(to: visibleItems)
                    if !visibleItems.isEmpty || isComplete {
                        self.initialFeedReadyUserID = userID
                    }
                    if isComplete {
                        self.loadedUserID = userID
                        self.loadedFriendIDs = friendIDs
                        self.loadedFriendProfiles = friendProfiles ?? []
                        self.hasLoadedFeed = true
                        if self.shouldLoadNextPageWhenFeedCompletes {
                            self.shouldLoadNextPageWhenFeedCompletes = false
                            self.advancePageIfAvailable()
                        }
                    }
                    self.visibleItemCount = min(
                        self.allItems.count,
                        max(self.visibleItemCount, min(5, self.allItems.count))
                    )
                    self.items = Array(self.allItems.prefix(self.visibleItemCount))
                    self.revealItems(for: currentVersion)
                }

            if let friendProfiles {
                try await getFriendsCapricesUseCase.observeProgressiveFeed(
                    userID: userID,
                    friends: friendProfiles,
                    limit: 200,
                    onUpdate: onUpdate
                )
            } else {
                try await getFriendsCapricesUseCase.observeProgressiveFeed(
                    userID: userID,
                    limit: 200,
                    onUpdate: onUpdate
                )
            }

            try Task.checkCancellation()
            guard currentVersion == loadVersion,
                  currentUserIDProvider() == userID else {
                return
            }
        } catch is CancellationError {
            // Una carga cancelada no se muestra como error.
        } catch {
            guard !Task.isCancelled,
                  currentVersion == loadVersion,
                  currentUserIDProvider() == userID else {
                return
            }

            let nsError = error as NSError
            print("[CapriceFeed] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            errorMessage = "No se pudieron cargar los caprichos. Inténtalo de nuevo."
            initialFeedReadyUserID = userID
        }
    }


    func reportCaprice(
        _ caprice: Caprice,
        reason: CapriceReportReason,
        details: String
    ) async -> Bool {
        guard let reportCapriceUseCase,
              let reporterUserID = currentUserIDProvider(),
              !reporterUserID.isEmpty else { return false }

        do {
            try await reportCapriceUseCase.execute(
                capriceID: caprice.id,
                capriceOwnerUserID: caprice.userID,
                reporterUserID: reporterUserID,
                reason: reason,
                details: details
            )
            guard currentUserIDProvider() == reporterUserID else { return false }
            removeReportedCapriceLocally(caprice.id)
            return true
        } catch {
            let nsError = error as NSError
            print("[CapriceReport] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            return false
        }
    }

    func removeReportedCapriceLocally(_ capriceID: String) {
        guard !capriceID.isEmpty else { return }
        reportedCapriceIDs.insert(capriceID)
        pruneReportedCaprices([capriceID])
    }

    func updateCapriceLocally(_ caprice: Caprice) {
        guard let index = allItems.firstIndex(where: { $0.id == caprice.id }) else { return }
        let item = allItems[index]
        allItems[index] = CapriceFeedItem(
            caprice: caprice,
            author: item.author,
            canOpenAuthorProfile: item.canOpenAuthorProfile,
            approximateDistanceMeters: item.approximateDistanceMeters
        )
        items = Array(allItems.prefix(visibleItemCount))
    }

    func removeCapriceLocally(_ capriceID: String) {
        guard !capriceID.isEmpty else { return }
        allItems.removeAll { $0.id == capriceID }
        visibleItemCount = min(visibleItemCount, allItems.count)
        items = Array(allItems.prefix(visibleItemCount))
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
                  self.currentUserIDProvider() == userID else { return }
            let newIDs = remoteIDs.subtracting(self.reportedCapriceIDs)
            self.reportedCapriceIDs.formUnion(remoteIDs)
            self.pruneReportedCaprices(newIDs)
            self.reportedIDsTask = nil
        }
    }

    private func resetReportedCapriceIDs() {
        reportedIDsTask?.cancel()
        reportedIDsTask = nil
        reportedCapriceIDs = []
        syncedReportedUserID = nil
    }

    private func pruneReportedCaprices(_ capriceIDs: Set<String>) {
        guard !capriceIDs.isEmpty else { return }
        allItems.removeAll { capriceIDs.contains($0.id) }
        visibleItemCount = min(visibleItemCount, allItems.count)
        items = Array(allItems.prefix(visibleItemCount))
    }

    private func revealItems(for version: Int) {
        guard revealTask == nil else { return }
        guard visibleItemCount < min(pageLimit, allItems.count) else {
            return
        }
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
                  self.visibleItemCount < min(self.pageLimit, self.allItems.count) {
                let start = self.visibleItemCount
                let end = min(start + 5, min(self.pageLimit, self.allItems.count))
                self.visibleItemCount = end
                self.items = Array(self.allItems.prefix(end))
                if end < min(self.pageLimit, self.allItems.count) {
                    try? await Task.sleep(nanoseconds: 60_000_000)
                }
            }
        }
    }

    private func advancePageIfAvailable() {
        guard pageLimit < allItems.count else { return }
        pageLimit = min(pageLimit + pageSize, maximumFeedCount)
        revealItems(for: loadVersion)
    }

    private func clearFeed() {
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false
        allItems = []
        items = []
        visibleItemCount = 0
        pageLimit = 10
        shouldLoadNextPageWhenFeedCompletes = false
    }

    private func refreshFriendsLocation(requestPermissionIfNeeded: Bool) async {
        guard let userID = currentUserIDProvider(), !userID.isEmpty else { return }
        guard !isRefreshingFriendsLocation else { return }
        isRefreshingFriendsLocation = true
        defer { isRefreshingFriendsLocation = false }

        locationAuthorizationStatus = locationRepository.authorizationStatus
        guard requestPermissionIfNeeded || locationAuthorizationStatus == .authorized else { return }
        if viewerLocationUserID != userID {
            applyViewerLocation(nil)
        }

        if locationAuthorizationStatus == .authorized,
           viewerLocation == nil,
           let cachedLocation = cachedViewerLocation(for: userID) {
            applyViewerLocation(cachedLocation)
        }

        do {
            let location = try await currentApproximateLocationWithRetry()
            try Task.checkCancellation()
            guard currentUserIDProvider() == userID else { return }

            applyViewerLocation(location)
            locationAuthorizationStatus = .authorized
            shouldShowLocationPermissionBanner = false

            let cellID = NearbyCellGrid.cellID(for: location)
            saveViewerLocationCell(cellID, for: userID)
            guard syncedLocationCells[userID] != cellID else { return }
            do {
                try await userProfileRepository.updateLocationCell(cellID, for: userID)
                guard currentUserIDProvider() == userID else { return }
                syncedLocationCells[userID] = cellID
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                let nsError = error as NSError
                print("[FriendsLocation] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            }
        } catch is CancellationError {
            // A cancelled location request does not affect feed loading.
        } catch DeviceLocationError.permissionDenied {
            guard currentUserIDProvider() == userID else { return }
            locationAuthorizationStatus = locationRepository.authorizationStatus
            shouldShowLocationPermissionBanner = true
            clearCachedViewerLocation(for: userID)
            applyViewerLocation(nil)
        } catch {
            // Approximate distance is optional; a location failure must not fail the feed.
            if locationRepository.authorizationStatus == .notDetermined,
               promptedLocationUserID == userID {
                promptedLocationUserID = nil
            }
        }
    }

    private func applyViewerLocation(_ location: ApproximateLocation?) {
        viewerLocation = location
        viewerLocationUserID = location == nil ? nil : currentUserIDProvider()
        allItems = addingDistances(to: allItems)
        items = Array(allItems.prefix(visibleItemCount))
    }

    private func cachedViewerLocation(for userID: String) -> ApproximateLocation? {
        let defaults = UserDefaults.standard
        let cellKey = "caprichometro.friendsLocationCell.\(userID)"
        let timestampKey = "caprichometro.friendsLocationCell.savedAt.\(userID)"
        guard let cellID = defaults.string(forKey: cellKey),
              let savedAt = defaults.object(forKey: timestampKey) as? Date,
              let location = NearbyCellGrid.centerLocation(for: cellID) else {
            clearCachedViewerLocation(for: userID)
            return nil
        }
        let age = Date().timeIntervalSince(savedAt)
        guard age >= 0, age < cachedViewerLocationLifetime else {
            clearCachedViewerLocation(for: userID)
            return nil
        }
        return location
    }

    private func saveViewerLocationCell(_ cellID: String, for userID: String) {
        let defaults = UserDefaults.standard
        defaults.set(cellID, forKey: "caprichometro.friendsLocationCell.\(userID)")
        defaults.set(Date(), forKey: "caprichometro.friendsLocationCell.savedAt.\(userID)")
    }

    private func clearCachedViewerLocation(for userID: String?) {
        Self.clearPersistedViewerLocation(for: userID)
    }

    static func clearPersistedViewerLocation(for userID: String?) {
        guard let userID, !userID.isEmpty else { return }
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "caprichometro.friendsLocationCell.\(userID)")
        defaults.removeObject(forKey: "caprichometro.friendsLocationCell.savedAt.\(userID)")
    }

    private func currentApproximateLocationWithRetry() async throws -> ApproximateLocation {
        do {
            return try await locationRepository.currentApproximateLocation()
        } catch DeviceLocationError.locationUnavailable {
            try await Task.sleep(nanoseconds: 750_000_000)
            try Task.checkCancellation()
            return try await locationRepository.currentApproximateLocation()
        } catch DeviceLocationError.requestInProgress {
            try await Task.sleep(nanoseconds: 500_000_000)
            try Task.checkCancellation()
            return try await locationRepository.currentApproximateLocation()
        } catch {
            throw error
        }
    }

    private func addingDistances(to items: [CapriceFeedItem]) -> [CapriceFeedItem] {
        guard let viewerLocation else {
            return items.map { item in
                CapriceFeedItem(
                    caprice: item.caprice,
                    author: item.author,
                    canOpenAuthorProfile: item.canOpenAuthorProfile,
                    approximateDistanceMeters: nil
                )
            }
        }
        return items.map { item in
            let cellID = item.caprice.effectiveDistanceCell(
                authorLocationCell: item.author.locationCell
            )
            let distance = cellID.flatMap {
                NearbyCellGrid.distanceInMeters(from: viewerLocation, toCellID: $0)
            }
            return CapriceFeedItem(
                caprice: item.caprice,
                author: item.author,
                canOpenAuthorProfile: item.canOpenAuthorProfile,
                approximateDistanceMeters: distance
            )
        }
    }
}
