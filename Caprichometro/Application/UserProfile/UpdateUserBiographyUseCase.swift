import Foundation

enum UpdateUserBiographyError: Error {
    case missingUserID
    case emptyBiography
    case biographyTooLong
}

@MainActor
struct UpdateUserBiographyUseCase {
    static let maxLength = 160

    private let repository: any UserProfileRepository

    init(repository: any UserProfileRepository) {
        self.repository = repository
    }

    func execute(userID: String, biography: String) async throws {
        guard !userID.isEmpty else { throw UpdateUserBiographyError.missingUserID }
        guard !biography.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw UpdateUserBiographyError.emptyBiography
        }
        guard biography.count <= Self.maxLength else {
            throw UpdateUserBiographyError.biographyTooLong
        }
        try Task.checkCancellation()
        try await repository.updateBiography(biography, for: userID)
    }
}
