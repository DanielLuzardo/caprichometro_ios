//
//  LoadIncomingFriendRequestsUseCase.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//

import Foundation

struct IncomingFriendRequest: Identifiable {
    let friendshipID: String
    let sender: UserProfile
    let createdAt: Date

    var id: String { friendshipID }
}

enum LoadIncomingFriendRequestsError: Error {
    case missingUserID
    case senderProfileNotFound
    case friendProfileNotFound
}

@MainActor
struct LoadIncomingFriendRequestsUseCase {
    private let friendshipReadRepository: any FriendshipReadRepository
    private let userBlockRepository: any UserBlockRepository
    private let userProfileRepository: any UserProfileRepository

    init(
        friendshipReadRepository: any FriendshipReadRepository,
        userBlockRepository: any UserBlockRepository,
        userProfileRepository: any UserProfileRepository
    ) {
        self.friendshipReadRepository = friendshipReadRepository
        self.userBlockRepository = userBlockRepository
        self.userProfileRepository = userProfileRepository
    }

    func execute(
        for userID: String
    ) async throws -> [IncomingFriendRequest] {
        guard !userID.isEmpty else {
            throw LoadIncomingFriendRequestsError.missingUserID
        }

        let friendships = try await friendshipReadRepository
            .incomingRequests(for: userID)

        return try await incomingRequests(
            from: friendships,
            for: userID
        )
    }

    func incomingRequests(
        from friendships: [Friendship],
        for userID: String
    ) async throws -> [IncomingFriendRequest] {
        guard !userID.isEmpty else {
            throw LoadIncomingFriendRequestsError.missingUserID
        }

        var incomingRequests: [IncomingFriendRequest] = []

        for friendship in friendships {
            try Task.checkCancellation()

            guard
                friendship.status == .pending,
                friendship.requestedBy != userID,
                friendship.memberIDs.contains(userID)
            else {
                continue
            }

            if try await userBlockRepository.isBlocked(
                between: userID,
                and: friendship.requestedBy
            ) {
                continue
            }

            guard let sender = try await loadProfile(
                for: friendship.requestedBy
            ) else {
                continue
            }

            incomingRequests.append(
                IncomingFriendRequest(
                    friendshipID: friendship.id,
                    sender: sender,
                    createdAt: friendship.createdAt
                )
            )
        }

        return incomingRequests.sorted {
            $0.createdAt > $1.createdAt
        }
    }

    func friends(
        for userID: String
    ) async throws -> [UserProfile] {
        guard !userID.isEmpty else {
            throw LoadIncomingFriendRequestsError.missingUserID
        }

        let friendships = try await friendshipReadRepository
            .acceptedFriendships(for: userID)

        return try await friends(
            from: friendships,
            for: userID
        )
    }

    func friends(
        from friendships: [Friendship],
        for userID: String
    ) async throws -> [UserProfile] {
        guard !userID.isEmpty else {
            throw LoadIncomingFriendRequestsError.missingUserID
        }

        var friendIDSet = Set<String>()
        for friendship in friendships {
            try Task.checkCancellation()

            guard
                friendship.status == .accepted,
                friendship.memberIDs.contains(userID),
                let friendID = friendship.memberIDs.first(where: { $0 != userID })
            else {
                continue
            }

            friendIDSet.insert(friendID)
        }
        let friendIDs = friendIDSet.sorted()

        let friends = try await withThrowingTaskGroup(of: UserProfile?.self) { group in
            var pendingFriendIDs = friendIDs.makeIterator()

            func addLookup(for friendID: String) {
                group.addTask { @MainActor in
                    try Task.checkCancellation()

                    let isBlocked = try await userBlockRepository.isBlocked(
                        between: userID,
                        and: friendID
                    )
                    guard !isBlocked else {
                        return nil
                    }

                    try Task.checkCancellation()
                    return try await loadProfile(for: friendID)
                }
            }

            for _ in 0..<min(8, friendIDs.count) {
                if let friendID = pendingFriendIDs.next() {
                    addLookup(for: friendID)
                }
            }

            var resolvedFriends: [UserProfile] = []
            for try await friend in group {
                try Task.checkCancellation()
                if let friend {
                    resolvedFriends.append(friend)
                }

                if let friendID = pendingFriendIDs.next() {
                    addLookup(for: friendID)
                }
            }

            return resolvedFriends
        }

        return friends.sorted {
            $0.username.localizedCaseInsensitiveCompare($1.username)
                == .orderedAscending
        }
    }
    private func loadProfile(for userID: String) async throws -> UserProfile? {
        do {
            guard let profile = try await userProfileRepository.findByID(userID) else {
                print("[FriendRequests] Se omitió una relación sin perfil.")
                return nil
            }

            return profile
        } catch UserProfileRepositoryError.invalidUserProfileData {
            print("[FriendRequests] Se omitió una relación con un perfil mal formado.")
            return nil
        }
    }
}
