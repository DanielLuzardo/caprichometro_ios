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
    private let friendshipReadRepository: any FriendshipReadRepository

    init(friendshipReadRepository: any FriendshipReadRepository) {
        self.friendshipReadRepository = friendshipReadRepository
    }

    func execute(
        for userID: String
    ) throws -> AsyncThrowingStream<[Friendship], Error> {
        guard !userID.isEmpty else {
            throw ObserveFriendshipsError.missingUserID
        }

        return friendshipReadRepository.observeFriendships(
            for: userID
        )
    }
}
