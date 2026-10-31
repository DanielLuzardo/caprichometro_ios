//
//  ObserveFriendshipsUseCase.swift
//  Caprichometro
//
//  Created by Danii on 31/10/2026.
//

enum ObserveFriendshipsError: Error {
    case missingUserID
}

@MainActor
struct ObserveFriendshipsUseCase {
    private let friendshipRepository: any FriendshipRepository

    init(friendshipRepository: any FriendshipRepository) {
        self.friendshipRepository = friendshipRepository
    }

    func execute(
        for userID: String
    ) throws -> AsyncThrowingStream<[Friendship], Error> {
        guard !userID.isEmpty else {
            throw ObserveFriendshipsError.missingUserID
        }

        return friendshipRepository.observeFriendships(
            for: userID
        )
    }
}
