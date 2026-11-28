import Foundation

@MainActor
struct CompleteSocialSignInUseCase {
    private let authUseCases: AuthUseCases
    private let userProfileRepository: any UserProfileRepository

    init(
        authUseCases: AuthUseCases,
        userProfileRepository: any UserProfileRepository
    ) {
        self.authUseCases = authUseCases
        self.userProfileRepository = userProfileRepository
    }

    func execute(provider: SocialProvider) async throws {
        let user = try await authUseCases.signIn(provider: provider)

        do {
            if try await userProfileRepository.findByID(user.id) != nil {
                return
            }

            let username = try await makeAvailableUsername(for: user)
            let profile = UserProfile(
                id: user.id,
                username: username,
                createdAt: Date()
            )
            try await userProfileRepository.save(profile)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // Do not leave a social session active without its required profile.
            try? authUseCases.signOut()
            throw error
        }
    }

    private func makeAvailableUsername(for user: AuthenticatedUser) async throws -> String {
        let emailUsername = user.email.split(separator: "@", maxSplits: 1).first.map(String.init) ?? ""
        let rawUsername = emailUsername.isEmpty ? user.displayName : emailUsername
        let allowedScalars = UsernameRules.normalize(rawUsername).unicodeScalars.filter {
            (48...57).contains($0.value)
                || (97...122).contains($0.value)
                || $0.value == 95
        }
        let cleanedUsername = String(String.UnicodeScalarView(allowedScalars))

        let baseUsername: String
        switch cleanedUsername.count {
        case 3...15:
            baseUsername = cleanedUsername
        case 16...:
            baseUsername = String(cleanedUsername.prefix(12))
        default:
            baseUsername = "user"
        }

        if try await userProfileRepository.isUsernameAvailable(baseUsername) {
            return baseUsername
        }

        let prefix = String(baseUsername.prefix(11))
        for _ in 1...10 {
            let candidate = "\(prefix)\(Int.random(in: 100..<999))"
            if try await userProfileRepository.isUsernameAvailable(candidate) {
                return candidate
            }
        }

        let timestampSuffix = Int(Date().timeIntervalSince1970 * 1_000) % 100_000
        return "\(baseUsername.prefix(9))\(timestampSuffix)"
    }
}
