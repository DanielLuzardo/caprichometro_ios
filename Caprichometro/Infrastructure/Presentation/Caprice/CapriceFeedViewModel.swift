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
    var currentUserID: String? { currentUserIDProvider() }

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

    private let pageSize = 10
    private let prefetchThreshold = 5
    private let maximumFeedCount = 200

    private let getFriendsCapricesUseCase: GetFriendsCapricesUseCase
    private let currentUserIDProvider: @MainActor () -> String?

    @ObservationIgnored
    private var loadVersion = 0

    init(
        getFriendsCapricesUseCase: GetFriendsCapricesUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.getFriendsCapricesUseCase = getFriendsCapricesUseCase
        self.currentUserIDProvider = currentUserIDProvider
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
        }
        await load()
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
            loadedUserID = nil
            loadedFriendIDs = []
            loadedFriendProfiles = []
            hasLoadedFeed = false
            clearFeed()
            isLoading = false
            errorMessage = "Inicia sesión para ver los caprichos."
            return
        }

        if loadedUserID != userID {
            clearFeed()
            hasLoadedFeed = false
        }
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
                    self.allItems = loadedItems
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
                        loadedItems.count,
                        max(self.visibleItemCount, min(5, loadedItems.count))
                    )
                    self.items = Array(loadedItems.prefix(self.visibleItemCount))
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
        }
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
}
