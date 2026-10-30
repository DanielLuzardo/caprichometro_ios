import Foundation

enum RemoveFriendError: Error {
    case missingUserID
    case cannotRemoveYourself
}

@MainActor
struct RemoveFriendUseCase {
    private let friendshipRepository: any FriendshipRepository

    init(friendshipRepository: any FriendshipRepository) {
        self.friendshipRepository = friendshipRepository
    }

    func execute(userID: String, friendID: String) async throws {
        guard !userID.isEmpty, !friendID.isEmpty else {
            throw RemoveFriendError.missingUserID
        }

        guard userID != friendID else {
            throw RemoveFriendError.cannotRemoveYourself
        }

        try await friendshipRepository.removeFriendship(between: userID, and: friendID)
    }
}
