//
//  SendFriendRequestUseCase.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import Foundation

enum SendFriendRequestError: Error {
    case missingUserID
    case cannotRequestYourself
}

@MainActor
struct SendFriendRequestUseCase {
    private let friendshipMutationRepository: any FriendshipMutationRepository

    init(friendshipMutationRepository: any FriendshipMutationRepository) {
        self.friendshipMutationRepository = friendshipMutationRepository
    }

    func execute(
        requesterID: String,
        recipientID: String
    ) async throws {
        guard !requesterID.isEmpty, !recipientID.isEmpty else {
            throw SendFriendRequestError.missingUserID
        }

        guard requesterID != recipientID else {
            throw SendFriendRequestError.cannotRequestYourself
        }

        try await friendshipMutationRepository.sendRequest(
            from: requesterID,
            to: recipientID
        )
    }
}
