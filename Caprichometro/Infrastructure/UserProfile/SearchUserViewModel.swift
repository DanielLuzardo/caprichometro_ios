//
//  SearchUserViewModel.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class SearchUserViewModel {
    var username = ""

    private(set) var isSearching = false
    private(set) var currentUsername: String?
    private(set) var result: UserProfile?
    private(set) var hasSearched = false
    private(set) var errorMessage: String?
    private(set) var isSendingFriendRequest = false
    private(set) var hasSentFriendRequest = false
    private(set) var requestAlreadyExists = false
    private(set) var isFriendRequestBlocked = false
    private(set) var friendRequestMessage: String?
    private(set) var friendRequestMessageIsError = false

    private let sendFriendRequestUseCase: SendFriendRequestUseCase
    private let getCurrentUserProfileUseCase: GetUserProfileUseCase
    private let currentUserIDProvider: @MainActor () -> String?

    private let searchUserByUsernameUseCase: SearchUserByUsernameUseCase

    init(
        searchUserByUsernameUseCase: SearchUserByUsernameUseCase,
        getCurrentUserProfileUseCase: GetUserProfileUseCase,
        sendFriendRequestUseCase: SendFriendRequestUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.searchUserByUsernameUseCase = searchUserByUsernameUseCase
        self.getCurrentUserProfileUseCase = getCurrentUserProfileUseCase
        self.sendFriendRequestUseCase = sendFriendRequestUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    var canSearch: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isSearching
    }

    func loadCurrentUsername() async {
        guard currentUsername == nil,
              let userID = currentUserIDProvider() else {
            return
        }

        do {
            currentUsername = try await getCurrentUserProfileUseCase.execute(userID: userID).username
        } catch {
            // The invite action remains hidden if the signed-in profile cannot be loaded.
        }
    }

    func search() async {
        guard canSearch else { return }
        hasSentFriendRequest = false
        requestAlreadyExists = false
        isFriendRequestBlocked = false
        friendRequestMessage = nil
        friendRequestMessageIsError = false
        result = nil
        hasSearched = false
        errorMessage = nil
        isSearching = true
        defer { isSearching = false }

        do {
            result = try await searchUserByUsernameUseCase.execute(
                username: username
            )
            hasSearched = true
        } catch SearchUserByUsernameError.invalidUsername {
            errorMessage =
                "Usa de 3 a 20 letras, números o guiones bajos."
        } catch {
            errorMessage = "No se pudo buscar el usuario. Inténtalo de nuevo."
        }
    }

    func prepareResult(for profile: UserProfile) {
        username = profile.username
        result = profile
        hasSearched = true
        errorMessage = nil
        isSendingFriendRequest = false
        hasSentFriendRequest = false
        requestAlreadyExists = false
        isFriendRequestBlocked = false
        friendRequestMessage = nil
        friendRequestMessageIsError = false
    }

    var isCurrentUserResult: Bool {
        guard let result,
              let currentUserID = currentUserIDProvider() else {
            return false
        }

        return result.id == currentUserID
    }

    var canSendFriendRequest: Bool {
        guard let result,
              let currentUserID = currentUserIDProvider() else {
            return false
        }

        return result.id != currentUserID
            && !isSearching
            && !isSendingFriendRequest
            && !hasSentFriendRequest
            && !requestAlreadyExists
            && !isFriendRequestBlocked
    }

    func resetFriendRequestState(for userID: String) {
        guard result?.id == userID else { return }
        hasSentFriendRequest = false
        requestAlreadyExists = false
        isFriendRequestBlocked = false
        friendRequestMessage = nil
        friendRequestMessageIsError = false
    }

    func markUserBlocked(_ userID: String) {
        guard let result, result.id == userID else { return }
        hasSentFriendRequest = false
        requestAlreadyExists = false
        isFriendRequestBlocked = true
        friendRequestMessage = "Has bloqueado a @\(result.username)."
        friendRequestMessageIsError = false
    }

    func sendFriendRequest() async {
        guard canSendFriendRequest,
              let recipient = result,
              let requesterID = currentUserIDProvider() else {
            return
        }

        friendRequestMessage = nil
        friendRequestMessageIsError = false
        isSendingFriendRequest = true
        defer { isSendingFriendRequest = false }

        do {
            try await sendFriendRequestUseCase.execute(
                requesterID: requesterID,
                recipientID: recipient.id
            )

            hasSentFriendRequest = true
            friendRequestMessage = "Solicitud enviada a @\(recipient.username)."
        } catch FriendshipRepositoryError.userBlocked {
            isFriendRequestBlocked = true
            friendRequestMessage = "No se pueden enviar solicitudes entre estos usuarios."
            friendRequestMessageIsError = true
        } catch FriendshipRepositoryError.relationshipAlreadyExists {
            requestAlreadyExists = true
            friendRequestMessage = "Ya existe una solicitud o ya sois amigos."
            friendRequestMessageIsError = true
        } catch {
            friendRequestMessage = "No se pudo enviar la solicitud. Inténtalo de nuevo."
            friendRequestMessageIsError = true
        }
    }
}
