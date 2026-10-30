import Foundation

enum BlockUserError: Error {
    case missingUserID
    case cannotBlockYourself
}

@MainActor
struct BlockUserUseCase {
    private let friendshipRepository: any FriendshipRepository

    init(friendshipRepository: any FriendshipRepository) {
        self.friendshipRepository = friendshipRepository
    }

    func execute(blockerID: String, blockedUserID: String) async throws {
        guard !blockerID.isEmpty, !blockedUserID.isEmpty else {
            throw BlockUserError.missingUserID
        }
        guard blockerID != blockedUserID else {
            throw BlockUserError.cannotBlockYourself
        }

        try await friendshipRepository.blockUser(blockedUserID, by: blockerID)
    }
}
