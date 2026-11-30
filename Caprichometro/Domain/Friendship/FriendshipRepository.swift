//
//  FriendshipRepository.swift
//  Caprichometro
//
//  Created by Danii on 25/10/2026.
//
enum FriendshipRepositoryError: Error {
    case relationshipAlreadyExists
    case invalidFriendshipData
    case friendshipNotFound
    case cannotRespondToFriendRequest
    case cannotRemoveFriendship
    case userBlocked
}

@MainActor
protocol FriendshipReadRepository: AnyObject {
    func incomingRequests(for userID: String) async throws -> [Friendship]
    func acceptedFriendships(for userID: String) async throws -> [Friendship]
    func observeFriendships(for userID: String) -> AsyncThrowingStream<[Friendship], Error>
}

@MainActor
protocol FriendshipMutationRepository: AnyObject {
    func sendRequest(
        from requesterID: String,
        to recipientID: String
    ) async throws

    func removeFriendship(between userID: String, and friendID: String) async throws
    func deleteFriendships(for userID: String) async throws
    func respond(
        to friendshipID: String,
        by userID: String,
        with decision: FriendRequestDecision
    ) async throws
}

@MainActor
protocol UserBlockRepository: AnyObject {
    func deleteBlocks(for userID: String) async throws
    func blockUser(_ blockedUserID: String, by blockerID: String) async throws
    func blockedUserIDs(for userID: String) async throws -> [String]
    func unblockUser(_ blockedUserID: String, by blockerID: String) async throws
    func isBlocked(between userID: String, and otherUserID: String) async throws -> Bool
}

/// Puerto compuesto para el adaptador de Firestore y los dobles de prueba.
@MainActor
protocol FriendshipRepository: FriendshipReadRepository,
    FriendshipMutationRepository,
    UserBlockRepository {
}
