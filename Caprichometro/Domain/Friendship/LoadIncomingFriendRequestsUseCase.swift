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
    private let friendshipRepository: any FriendshipRepository
    private let userProfileRepository: any UserProfileRepository

    init(
        friendshipRepository: any FriendshipRepository,
        userProfileRepository: any UserProfileRepository
    ) {
        self.friendshipRepository = friendshipRepository
        self.userProfileRepository = userProfileRepository
    }

    func execute(
        for userID: String
    ) async throws -> [IncomingFriendRequest] {
        guard !userID.isEmpty else {
            throw LoadIncomingFriendRequestsError.missingUserID
        }

        let friendships = try await friendshipRepository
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

            if try await friendshipRepository.isBlocked(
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

        let friendships = try await friendshipRepository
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

        var friends: [UserProfile] = []

        for friendship in friendships {
            try Task.checkCancellation()

            guard
                friendship.status == .accepted,
                friendship.memberIDs.contains(userID),
                let friendID = friendship.memberIDs.first(
                    where: { $0 != userID }
                )
            else {
                continue
            }

            if try await friendshipRepository.isBlocked(
                between: userID,
                and: friendID
            ) {
                continue
            }

            guard let friend = try await loadProfile(
                for: friendID
            ) else {
                continue
            }

            friends.append(friend)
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
