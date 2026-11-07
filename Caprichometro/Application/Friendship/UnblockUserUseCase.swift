enum UnblockUserError: Error {
    case missingUserID
    case cannotUnblockYourself
}

@MainActor
struct UnblockUserUseCase {
    private let friendshipRepository: any FriendshipRepository

    init(friendshipRepository: any FriendshipRepository) {
        self.friendshipRepository = friendshipRepository
    }

    func execute(blockerID: String, blockedUserID: String) async throws {
        guard !blockerID.isEmpty, !blockedUserID.isEmpty else {
            throw UnblockUserError.missingUserID
        }
        guard blockerID != blockedUserID else {
            throw UnblockUserError.cannotUnblockYourself
        }
        try Task.checkCancellation()
        try await friendshipRepository.unblockUser(blockedUserID, by: blockerID)
    }
}
