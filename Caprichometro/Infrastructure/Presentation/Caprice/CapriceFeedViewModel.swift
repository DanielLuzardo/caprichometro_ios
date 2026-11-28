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
    private(set) var errorMessage: String?
    private(set) var hasLoadedFeed = false
    var currentUserID: String? { currentUserIDProvider() }

    @ObservationIgnored private var loadedUserID: String?
    @ObservationIgnored private var loadedFriendIDs: [String] = []
    @ObservationIgnored private var requestedFriendIDs: [String] = []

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
        if loadedUserID != currentUserIDProvider() {
            items = []
            hasLoadedFeed = false
        } else if loadedFriendIDs != friendIDs {
            let currentFriendIDs = Set(friendIDs)
            items.removeAll { !currentFriendIDs.contains($0.author.id) }
            hasLoadedFeed = false
        }
        await load()
    }

    func removeItems(byAuthorIDs authorIDs: Set<String>) {
        guard !authorIDs.isEmpty else { return }
        items.removeAll { authorIDs.contains($0.author.id) }
    }

    // El refresco manual y Reintentar siempre vuelven a consultar.
    func load() async {
        loadVersion += 1
        let currentVersion = loadVersion

        let friendIDs = requestedFriendIDs
        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            loadedUserID = nil
            loadedFriendIDs = []
            hasLoadedFeed = false
            items = []
            isLoading = false
            errorMessage = "Inicia sesión para ver los caprichos."
            return
        }

        if loadedUserID != userID {
            items = []
            hasLoadedFeed = false
        }
        isLoading = true
        errorMessage = nil

        defer {
            if currentVersion == loadVersion {
                isLoading = false
            }
        }

        do {
            let loadedItems = try await getFriendsCapricesUseCase.execute(
                userID: userID,
                limit: 20
            )

            try Task.checkCancellation()

            guard currentVersion == loadVersion,
                  currentUserIDProvider() == userID else {
                return
            }

            items = loadedItems
            loadedUserID = userID
            loadedFriendIDs = friendIDs
            hasLoadedFeed = true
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
}
