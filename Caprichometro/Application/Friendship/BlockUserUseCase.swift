import Foundation

enum BlockUserError: Error {
    case missingUserID
    case cannotBlockYourself
}

@MainActor
struct BlockUserUseCase {
    private let userBlockRepository: any UserBlockRepository

    init(userBlockRepository: any UserBlockRepository) {
        self.userBlockRepository = userBlockRepository
    }

    func execute(blockerID: String, blockedUserID: String) async throws {
        guard !blockerID.isEmpty, !blockedUserID.isEmpty else {
            throw BlockUserError.missingUserID
        }
        guard blockerID != blockedUserID else {
            throw BlockUserError.cannotBlockYourself
        }

        try await userBlockRepository.blockUser(blockedUserID, by: blockerID)
    }
}
