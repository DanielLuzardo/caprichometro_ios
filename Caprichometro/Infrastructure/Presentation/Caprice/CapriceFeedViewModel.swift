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
    private(set) var totalAvailableCount = 0
    private(set) var canLoadMore = false
    private(set) var nextPageCount = 0
    var currentUserID: String? { currentUserIDProvider() }

    @ObservationIgnored private var loadedUserID: String?
    @ObservationIgnored private var loadedFriendIDs: [String] = []
    @ObservationIgnored private var requestedFriendIDs: [String] = []
    @ObservationIgnored private var allItems: [CapriceFeedItem] = []
    @ObservationIgnored private var visibleItemCount = 0
    @ObservationIgnored private var pageLimit = 20
    @ObservationIgnored private var revealTask: Task<Void, Never>?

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
        let friendIDs = Array(Set(friendIDs)).sorted()
        requestedFriendIDs = friendIDs
        if hasLoadedFeed, loadedUserID == currentUserIDProvider(), loadedFriendIDs == friendIDs {
            return
        }
        if loadedUserID != currentUserIDProvider() || loadedFriendIDs != friendIDs {
            clearFeed()
            hasLoadedFeed = false
        }
        await load()
    }

    func loadMore() {
        guard canLoadMore, !isRevealingItems else { return }
        pageLimit += 20
        revealItems(for: loadVersion)
    }

    // El refresco manual y Reintentar siempre vuelven a consultar.
    func load() async {
        loadVersion += 1
        let currentVersion = loadVersion
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false

        let friendIDs = requestedFriendIDs
        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            loadedUserID = nil
            loadedFriendIDs = []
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
            try await getFriendsCapricesUseCase.observeProgressiveFeed(
                userID: userID,
                limit: 200
            ) { [weak self] loadedItems, isComplete in
                guard let self,
                      currentVersion == self.loadVersion,
                      self.currentUserIDProvider() == userID else {
                    return
                }

                // Durante el refresco conserva la lista actual hasta completar la ronda.
                guard !isRefreshingLoadedFeed || isComplete else { return }
                self.allItems = loadedItems
                self.totalAvailableCount = loadedItems.count
                if isComplete {
                    self.loadedUserID = userID
                    self.loadedFriendIDs = friendIDs
                    self.hasLoadedFeed = true
                }
                self.visibleItemCount = min(
                    loadedItems.count,
                    max(self.visibleItemCount, min(5, loadedItems.count))
                )
                self.items = Array(loadedItems.prefix(self.visibleItemCount))
                self.updatePaginationState()
                self.revealItems(for: currentVersion)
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
            updatePaginationState()
            return
        }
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
                  self.visibleItemCount < min(self.pageLimit, self.allItems.count) {
                let start = self.visibleItemCount
                let end = min(start + 5, min(self.pageLimit, self.allItems.count))
                self.visibleItemCount = end
                self.items = Array(self.allItems.prefix(end))
                self.updatePaginationState()
                if end < min(self.pageLimit, self.allItems.count) {
                    try? await Task.sleep(nanoseconds: 60_000_000)
                }
            }
        }
    }

    private func updatePaginationState() {
        totalAvailableCount = allItems.count
        let remainingCount = max(0, allItems.count - visibleItemCount)
        canLoadMore = hasLoadedFeed && !isRevealingItems && remainingCount > 0
        nextPageCount = min(20, remainingCount)
    }

    private func clearFeed() {
        revealTask?.cancel()
        revealTask = nil
        isRevealingItems = false
        allItems = []
        items = []
        totalAvailableCount = 0
        visibleItemCount = 0
        pageLimit = 20
        canLoadMore = false
        nextPageCount = 0
    }
}
