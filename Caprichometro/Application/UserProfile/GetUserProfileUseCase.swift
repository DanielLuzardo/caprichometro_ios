@MainActor
enum GetUserProfileError: Error {
    case invalidUserID
    case profileNotFound
}

@MainActor
struct GetUserProfileUseCase {
    private let repository: any UserProfileRepository

    init(repository: any UserProfileRepository) {
        self.repository = repository
    }

    func execute(userID: String) async throws -> UserProfile {
        guard !userID.isEmpty else {
            throw GetUserProfileError.invalidUserID
        }

        guard let profile = try await repository.findByID(userID) else {
            throw GetUserProfileError.profileNotFound
        }

        return profile
    }
}
