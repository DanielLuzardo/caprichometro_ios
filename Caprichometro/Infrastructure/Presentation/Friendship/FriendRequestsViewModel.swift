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
    private(set) var hasLoadedFriends = false
    private(set) var sentFriendRequestUserIDs: Set<String> = []
    private(set) var blockedUserIDs: Set<String> = []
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
    
    private let observeUseCase: ObserveFriendshipsUseCase

    @ObservationIgnored
    private var observationTask: Task<Void, Never>?

    @ObservationIgnored
    private var observedUserID: String?

    init(
        loadUseCase: LoadIncomingFriendRequestsUseCase,
        observeUseCase: ObserveFriendshipsUseCase,
        respondUseCase: RespondToFriendRequestUseCase,
        removeFriendUseCase: RemoveFriendUseCase,
        blockUserUseCase: BlockUserUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.loadUseCase = loadUseCase
        self.observeUseCase = observeUseCase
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

        async let requestsTask = loadUseCase.execute(for: userID)
        async let friendsTask = loadUseCase.friends(for: userID)

        do {
            friends = try await friendsTask
            hasLoadedFriends = true
        } catch {
            if errorMessage == nil {
                errorMessage = "No se pudieron cargar los amigos."
            }
        }

        do {
            requests = try await requestsTask
        } catch {
            let nsError = error as NSError
            print("[FriendRequests] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            errorMessage = "No se pudieron cargar las solicitudes."
        }
    }

    
    func startObserving() {
        guard let userID = currentUserIDProvider() else {
            stopObserving()
            errorMessage = "Inicia sesión para ver tus amistades."
            return
        }

        guard
            observationTask == nil || observedUserID != userID
        else {
            return
        }

        stopObserving()

        observedUserID = userID
        hasLoadedFriends = false
        isLoading = true
        errorMessage = nil

        let observeUseCase = self.observeUseCase
        let loadUseCase = self.loadUseCase

        observationTask = Task { @MainActor [weak self] in
            defer {
                if !Task.isCancelled,
                   self?.observedUserID == userID {
                    self?.observationTask = nil
                    self?.observedUserID = nil
                    self?.isLoading = false
                }
            }

            do {
                let updates = try observeUseCase.execute(
                    for: userID
                )

                for try await friendships in updates {
                    try Task.checkCancellation()

                    async let requestsTask = loadUseCase.incomingRequests(
                        from: friendships,
                        for: userID
                    )
                    async let friendsTask = loadUseCase.friends(
                        from: friendships,
                        for: userID
                    )
                    let updatedFriends = try await friendsTask
                    let updatedSentFriendRequestUserIDs = Set(
                        friendships.compactMap { friendship -> String? in
                            guard friendship.status == .pending,
                                  friendship.requestedBy == userID,
                                  friendship.memberIDs.count == 2 else {
                                return nil
                            }

                            return friendship.memberIDs.first { $0 != userID }
                        }
                    )

                    try Task.checkCancellation()

                    guard
                        let self,
                        self.observedUserID == userID,
                        self.currentUserIDProvider() == userID
                    else {
                        return
                    }

                    self.friends = updatedFriends
                    self.hasLoadedFriends = true

                    let updatedRequests = try await requestsTask
                    try Task.checkCancellation()

                    guard
                        self.observedUserID == userID,
                        self.currentUserIDProvider() == userID
                    else {
                        return
                    }

                    self.requests = updatedRequests
                    self.sentFriendRequestUserIDs = updatedSentFriendRequestUserIDs
                    self.isLoading = false
                    self.errorMessage = nil
                }
            } catch is CancellationError {
                // Cancellation is part of stopping the observation.
            } catch {
                guard
                    !Task.isCancelled,
                    let self,
                    self.observedUserID == userID,
                    self.currentUserIDProvider() == userID
                else {
                    return
                }

                let nsError = error as NSError

                print(
                    "[FriendRequests] \(nsError.domain) "
                    + "(\(nsError.code)): \(nsError.localizedDescription)"
                )

                self.errorMessage =
                    "No se pudieron actualizar las amistades. Inténtalo de nuevo."
            }
        }
    }

    func stopObserving() {
        observationTask?.cancel()
        observationTask = nil
        observedUserID = nil

        requests = []
        friends = []
        hasLoadedFriends = false
        sentFriendRequestUserIDs = []
        blockedUserIDs = []
        isLoading = false
        errorMessage = nil
    }
    func restartObserving() {
        guard !isProcessingFriendship else { return }

        stopObserving()
        startObserving()
    }
    deinit {
        observationTask?.cancel()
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
            guard !Task.isCancelled, currentUserIDProvider() == userID else { return false }
            friends.removeAll { $0.id == friend.id }
            return true
        } catch FriendshipRepositoryError.cannotRemoveFriendship {
            guard !Task.isCancelled, currentUserIDProvider() == userID else { return false }
            errorMessage = "La relación ha cambiado. Actualiza la lista de amigos."
        } catch {
            guard !Task.isCancelled, currentUserIDProvider() == userID else { return false }
            errorMessage = "No se pudo eliminar la amistad. Inténtalo de nuevo."
        }

        return false
    }

    @discardableResult
    func blockUser(_ user: UserProfile) async -> Bool {
        await blockUser(userID: user.id)
    }

    @discardableResult
    func blockUser(userID: String) async -> Bool {
        guard !isProcessingFriendship else { return false }
        guard !userID.isEmpty else { return false }
        guard let blockerID = currentUserIDProvider() else {
            errorMessage = "Inicia sesión para bloquear usuarios."
            return false
        }

        errorMessage = nil
        blockingUserID = userID
        defer { blockingUserID = nil }

        do {
            try await blockUserUseCase.execute(blockerID: blockerID, blockedUserID: userID)
            guard !Task.isCancelled, currentUserIDProvider() == blockerID else { return false }
            friends.removeAll { $0.id == userID }
            requests.removeAll { $0.sender.id == userID }
            sentFriendRequestUserIDs.remove(userID)
            blockedUserIDs.insert(userID)
            return true
        } catch {
            guard !Task.isCancelled, currentUserIDProvider() == blockerID else { return false }
            errorMessage = "No se pudo bloquear al usuario. Inténtalo de nuevo."
            return false
        }
    }
}
