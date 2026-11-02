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

    func load() async {
        loadVersion += 1
        let currentVersion = loadVersion

        guard let userID = currentUserIDProvider() else {
            items = []
            isLoading = false
            errorMessage = "Inicia sesión para ver los caprichos."
            return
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