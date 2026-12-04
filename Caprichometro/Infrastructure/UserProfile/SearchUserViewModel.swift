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
    @ObservationIgnored private var searchVersion = 0
    @ObservationIgnored private var suggestionsVersion = 0

    private(set) var isSearching = false
    private(set) var currentUsername: String?
    private(set) var result: UserProfile?
    private(set) var hasSearched = false
    private(set) var errorMessage: String?
    private(set) var usernameSuggestions: [String] = []
    private(set) var isLoadingSuggestions = false
    private(set) var hasLoadedSuggestions = false
    private(set) var suggestionsErrorMessage: String?
    private(set) var isSendingFriendRequest = false
    private(set) var hasSentFriendRequest = false
    private(set) var requestAlreadyExists = false
    private(set) var isFriendRequestBlocked = false
    private(set) var friendRequestMessage: String?
    private(set) var friendRequestMessageIsError = false

    private let sendFriendRequestUseCase: SendFriendRequestUseCase
    private let currentUserIDProvider: @MainActor () -> String?

    private let searchUserByUsernameUseCase: SearchUserByUsernameUseCase
    private let suggestUsernamesByPrefixUseCase: SuggestUsernamesByPrefixUseCase

    init(
        searchUserByUsernameUseCase: SearchUserByUsernameUseCase,
        suggestUsernamesByPrefixUseCase: SuggestUsernamesByPrefixUseCase,
        sendFriendRequestUseCase: SendFriendRequestUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.searchUserByUsernameUseCase = searchUserByUsernameUseCase
        self.suggestUsernamesByPrefixUseCase = suggestUsernamesByPrefixUseCase
        self.sendFriendRequestUseCase = sendFriendRequestUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    var canSearch: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isSearching
    }


    func search() async {
        let query = username
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        suggestionsVersion += 1
        usernameSuggestions = []
        isLoadingSuggestions = false
        hasLoadedSuggestions = false
        suggestionsErrorMessage = nil
        searchVersion += 1
        let version = searchVersion
        hasSentFriendRequest = false
        requestAlreadyExists = false
        isFriendRequestBlocked = false
        friendRequestMessage = nil
        friendRequestMessageIsError = false
        result = nil
        hasSearched = false
        errorMessage = nil
        isSearching = true
        defer { if version == searchVersion { isSearching = false } }

        do {
            let profile = try await searchUserByUsernameUseCase.execute(username: query)
            guard !Task.isCancelled, version == searchVersion, username == query else { return }
            result = profile
            hasSearched = true
        } catch is CancellationError {
            return
        } catch SearchUserByUsernameError.invalidUsername {
            guard !Task.isCancelled, version == searchVersion, username == query else { return }
            errorMessage =
                "Usa de 3 a 20 letras, números o guiones bajos."
        } catch {
            guard !Task.isCancelled, version == searchVersion, username == query else { return }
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
    func loadUsernameSuggestions(for rawQuery: String) async {
        guard rawQuery == username else { return }

        let query = UsernameRules.normalize(rawQuery)
        if result?.username != query {
            result = nil
            hasSearched = false
            errorMessage = nil
            hasSentFriendRequest = false
            requestAlreadyExists = false
            isFriendRequestBlocked = false
            friendRequestMessage = nil
            friendRequestMessageIsError = false
        }

        suggestionsVersion += 1
        let version = suggestionsVersion
        usernameSuggestions = []
        hasLoadedSuggestions = false
        suggestionsErrorMessage = nil

        guard !isSearching,
              query.count >= 3,
              UsernameRules.isValid(query) else {
            isLoadingSuggestions = false
            return
        }

        isLoadingSuggestions = true
        defer {
            if version == suggestionsVersion {
                isLoadingSuggestions = false
            }
        }

        do {
            try await Task.sleep(nanoseconds: 300_000_000)
            try Task.checkCancellation()
            guard version == suggestionsVersion,
                  rawQuery == username,
                  !isSearching else {
                return
            }

            let suggestions = try await suggestUsernamesByPrefixUseCase.execute(
                prefix: query
            )
            try Task.checkCancellation()
            guard version == suggestionsVersion,
                  rawQuery == username,
                  !isSearching else {
                return
            }
            usernameSuggestions = suggestions
            hasLoadedSuggestions = true
        } catch is CancellationError {
            return
        } catch {
            guard version == suggestionsVersion, rawQuery == username else { return }
            suggestionsErrorMessage = "No se pudieron cargar sugerencias. Puedes buscar el nombre completo."
            hasLoadedSuggestions = true
        }
    }

    func selectUsernameSuggestion(_ suggestion: String) async {
        username = suggestion
        await search()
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
