enum UnblockUserError: Error {
    case missingUserID
    case cannotUnblockYourself
}

@MainActor
struct UnblockUserUseCase {
    private let userBlockRepository: any UserBlockRepository

    init(userBlockRepository: any UserBlockRepository) {
        self.userBlockRepository = userBlockRepository
    }

    func execute(blockerID: String, blockedUserID: String) async throws {
        guard !blockerID.isEmpty, !blockedUserID.isEmpty else {
            throw UnblockUserError.missingUserID
        }
        guard blockerID != blockedUserID else {
            throw UnblockUserError.cannotUnblockYourself
        }
        try Task.checkCancellation()
        try await userBlockRepository.unblockUser(blockedUserID, by: blockerID)
    }
}
