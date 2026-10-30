//
//  FriendRequestsViewModel.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//


import Foundation
import Observation

@MainActor
@Observable
final class FriendRequestsViewModel {
    private(set) var requests: [IncomingFriendRequest] = []
    private(set) var friends: [UserProfile] = []
    private(set) var isLoading = false
    private(set) var processingRequestID: String?
    private(set) var removingFriendID: String?
    private(set) var blockingUserID: String?
    private(set) var errorMessage: String?

    private let loadUseCase: LoadIncomingFriendRequestsUseCase
    private let respondUseCase: RespondToFriendRequestUseCase
    private let removeFriendUseCase: RemoveFriendUseCase
    private let blockUserUseCase: BlockUserUseCase
    private let currentUserIDProvider: @MainActor () -> String?

    init(
        loadUseCase: LoadIncomingFriendRequestsUseCase,
        respondUseCase: RespondToFriendRequestUseCase,
        removeFriendUseCase: RemoveFriendUseCase,
        blockUserUseCase: BlockUserUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.loadUseCase = loadUseCase
        self.respondUseCase = respondUseCase
        self.removeFriendUseCase = removeFriendUseCase
        self.blockUserUseCase = blockUserUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    var isProcessingFriendship: Bool {
        isLoading || processingRequestID != nil || removingFriendID != nil || blockingUserID != nil
    }

    func load() async {
        guard !isProcessingFriendship else { return }

        guard let userID = currentUserIDProvider() else {
            errorMessage = "Inicia sesión para ver tus solicitudes."
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            requests = try await loadUseCase.execute(for: userID)
        } catch {
            let nsError = error as NSError
            print("[FriendRequests] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            errorMessage = "No se pudieron cargar las solicitudes."
        }

        do {
            friends = try await loadUseCase.friends(for: userID)
        } catch {
            if errorMessage == nil {
                errorMessage = "No se pudieron cargar los amigos."
            }
        }
    }

    @discardableResult
    func respond(
        to request: IncomingFriendRequest,
        with decision: FriendRequestDecision
    ) async -> Bool {
        guard !isProcessingFriendship else { return false }

        guard let userID = currentUserIDProvider() else {
            errorMessage = "Inicia sesión para responder."
            return false
        }

        errorMessage = nil
        processingRequestID = request.id
        defer { processingRequestID = nil }

        do {
            try await respondUseCase.execute(
                friendshipID: request.friendshipID,
                userID: userID,
                decision: decision
            )

            requests.removeAll { $0.id == request.id }

            if case .accept = decision,
               !friends.contains(where: { $0.id == request.sender.id }) {
                friends.append(request.sender)
                friends.sort {
                    $0.username.localizedCaseInsensitiveCompare($1.username)
                        == .orderedAscending
                }
            }
            return true
        } catch FriendshipRepositoryError.friendshipNotFound {
            errorMessage = "La solicitud ya no existe. Actualiza la bandeja."
        } catch FriendshipRepositoryError.cannotRespondToFriendRequest {
            errorMessage = "La solicitud ya no está pendiente. Actualiza la bandeja."
        } catch FriendshipRepositoryError.userBlocked {
            errorMessage = "No se puede responder a una solicitud entre usuarios bloqueados."
        } catch {
            errorMessage = "No se pudo responder a la solicitud."
        }
        return false
    }

    @discardableResult
    func removeFriend(_ friend: UserProfile) async -> Bool {
        guard !isProcessingFriendship else { return false }
        guard let userID = currentUserIDProvider() else {
            errorMessage = "Inicia sesión para eliminar amigos."
            return false
        }

        errorMessage = nil
        removingFriendID = friend.id
        defer { removingFriendID = nil }

        do {
            try await removeFriendUseCase.execute(userID: userID, friendID: friend.id)
            friends.removeAll { $0.id == friend.id }
            return true
        } catch FriendshipRepositoryError.cannotRemoveFriendship {
            errorMessage = "La relación ha cambiado. Actualiza la lista de amigos."
        } catch {
            errorMessage = "No se pudo eliminar la amistad. Inténtalo de nuevo."
        }

        return false
    }

    @discardableResult
    func blockUser(_ user: UserProfile) async -> Bool {
        guard !isProcessingFriendship else { return false }
        guard let blockerID = currentUserIDProvider() else {
            errorMessage = "Inicia sesión para bloquear usuarios."
            return false
        }

        errorMessage = nil
        blockingUserID = user.id
        defer { blockingUserID = nil }

        do {
            try await blockUserUseCase.execute(blockerID: blockerID, blockedUserID: user.id)
            friends.removeAll { $0.id == user.id }
            requests.removeAll { $0.sender.id == user.id }
            return true
        } catch {
            errorMessage = "No se pudo bloquear al usuario. Inténtalo de nuevo."
            return false
        }
    }
}
