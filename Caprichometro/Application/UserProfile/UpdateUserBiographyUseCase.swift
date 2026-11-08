import Foundation

enum UpdateUserBiographyError: Error {
    case missingUserID
}

@MainActor
struct UpdateUserBiographyUseCase {
    private let repository: any UserProfileRepository

    init(repository: any UserProfileRepository) {
        self.repository = repository
    }

    func execute(userID: String, biography: String) async throws {
        guard !userID.isEmpty else { throw UpdateUserBiographyError.missingUserID }
        try Task.checkCancellation()
        try await repository.updateBiography(biography, for: userID)
    }
}
