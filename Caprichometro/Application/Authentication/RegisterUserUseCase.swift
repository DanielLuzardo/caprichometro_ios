import Foundation

enum RegisterUserError: Error {
    case invalidUsername
    case accountCleanupFailed
}

@MainActor
struct RegisterUserUseCase {
    private let authUseCases: AuthUseCases
    private let userProfileRepository: any UserProfileRepository

    init(
        authUseCases: AuthUseCases,
        userProfileRepository: any UserProfileRepository
    ) {
        self.authUseCases = authUseCases
        self.userProfileRepository = userProfileRepository
    }

    func execute(
        username: String,
        email: String,
        password: String
    ) async throws {
        let normalizedUsername = UsernameRules.normalize(username)

        guard UsernameRules.isValid(normalizedUsername) else {
            throw RegisterUserError.invalidUsername
        }

        let userID = try await authUseCases.register(
            email: email,
            password: password
        )

        do {
            guard try await userProfileRepository
                .isUsernameAvailable(normalizedUsername) else {
                throw UserProfileRepositoryError.usernameAlreadyTaken
            }

            let profile = UserProfile(
                id: userID,
                username: normalizedUsername,
                createdAt: Date()
            )

            try await userProfileRepository.save(profile)
        } catch {
            let registrationError = error

            do {
                try await authUseCases.deleteAccount(userID: userID)
            } catch {
                // If Firebase cannot delete the new account, avoid leaving an
                // incomplete registration signed in.
                try? authUseCases.signOut()
                throw RegisterUserError.accountCleanupFailed
            }

            throw registrationError
        }
    }
}
