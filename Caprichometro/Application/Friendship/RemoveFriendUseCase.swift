import Foundation

enum RemoveFriendError: Error {
    case missingUserID
    case cannotRemoveYourself
}

@MainActor
struct RemoveFriendUseCase {
    private let friendshipMutationRepository: any FriendshipMutationRepository

    init(friendshipMutationRepository: any FriendshipMutationRepository) {
        self.friendshipMutationRepository = friendshipMutationRepository
    }

    func execute(userID: String, friendID: String) async throws {
        guard !userID.isEmpty, !friendID.isEmpty else {
            throw RemoveFriendError.missingUserID
        }

        guard userID != friendID else {
            throw RemoveFriendError.cannotRemoveYourself
        }

        try await friendshipMutationRepository.removeFriendship(between: userID, and: friendID)
    }
}
