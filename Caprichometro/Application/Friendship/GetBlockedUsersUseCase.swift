import Foundation

enum GetBlockedUsersError: Error {
    case missingUserID
}

@MainActor
struct GetBlockedUsersUseCase {
    private let friendshipRepository: any FriendshipRepository
    private let userProfileRepository: any UserProfileRepository

    init(
        friendshipRepository: any FriendshipRepository,
        userProfileRepository: any UserProfileRepository
    ) {
        self.friendshipRepository = friendshipRepository
        self.userProfileRepository = userProfileRepository
    }

    func execute(for userID: String) async throws -> [UserProfile] {
        guard !userID.isEmpty else { throw GetBlockedUsersError.missingUserID }
        try Task.checkCancellation()

        let blockedIDs = try await friendshipRepository.blockedUserIDs(for: userID)
        var profiles: [UserProfile] = []
        for blockedID in blockedIDs {
            try Task.checkCancellation()
            do {
                if let profile = try await userProfileRepository.findByID(blockedID) {
                    profiles.append(profile)
                }
            } catch UserProfileRepositoryError.invalidUserProfileData {
                // Un perfil roto no oculta al resto ni borra su bloqueo.
                continue
            }
        }

        try Task.checkCancellation()
        return profiles.sorted {
            $0.username.localizedCaseInsensitiveCompare($1.username) == .orderedAscending
        }
    }
}
