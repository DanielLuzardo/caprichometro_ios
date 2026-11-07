import Foundation

enum UpdateUserBiographyError: Error {
    case missingUserID
    case emptyBiography
}

@MainActor
struct UpdateUserBiographyUseCase {
    private let repository: any UserProfileRepository

    init(repository: any UserProfileRepository) {
        self.repository = repository
    }

    func execute(userID: String, biography: String) async throws {
        guard !userID.isEmpty else { throw UpdateUserBiographyError.missingUserID }
        guard !biography.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw UpdateUserBiographyError.emptyBiography
        }
        try Task.checkCancellation()
        try await repository.updateBiography(biography, for: userID)
    }
}
