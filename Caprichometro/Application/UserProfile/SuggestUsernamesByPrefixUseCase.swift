import Foundation

@MainActor
struct SuggestUsernamesByPrefixUseCase {
    private static let maximumResults = 10

    private let userProfileRepository: any UserProfileRepository

    init(userProfileRepository: any UserProfileRepository) {
        self.userProfileRepository = userProfileRepository
    }

    func execute(prefix: String) async throws -> [String] {
        let normalizedPrefix = UsernameRules.normalize(prefix)
        guard UsernameRules.isValid(normalizedPrefix) else { return [] }

        try Task.checkCancellation()

        let usernames = try await userProfileRepository.findUsernames(
            matchingPrefix: normalizedPrefix,
            limit: Self.maximumResults
        )

        try Task.checkCancellation()
        return usernames
            .filter { $0.hasPrefix(normalizedPrefix) }
            .sorted()
            .prefix(Self.maximumResults)
            .map { $0 }
    }
}
