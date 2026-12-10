import Foundation
@testable import Caprichometro

@MainActor
final class FeedTestCapriceRepository: CapriceRepository {
    var caprices: [String: [Caprice]] = [:]
    var error: Error?
    var batchHandler: (@MainActor () async throws -> [Caprice])?
    private(set) var requestedUsers: [String] = []
    private(set) var requestedBatches: [[String]] = []
    private(set) var requestedBatchLimits: [Int] = []

    func getCaprices(userID: String, limit: Int) async throws -> [Caprice] {
        requestedUsers.append(userID)
        if let error { throw error }
        return Array(caprices[userID, default: []].prefix(limit))
    }

    func getCaprices(userIDs: [String], limitPerUser: Int) async throws -> [Caprice] {
        requestedBatches.append(userIDs)
        requestedBatchLimits.append(limitPerUser)
        if let error { throw error }
        if let batchHandler { return try await batchHandler() }
        return userIDs.flatMap { caprices[$0, default: []].prefix(limitPerUser) }
    }

    func save(_ caprice: Caprice) async throws -> String { caprice.id }
    func deleteCaprices(for userID: String) async throws { caprices[userID] = nil }
}

@MainActor
final class FeedTestProfileRepository: UserProfileRepository {
    var profiles: [String: UserProfile] = [:]
    var usernameHandler: (@MainActor (String) async throws -> UserProfile?)?
    var error: Error?
    var updateError: Error?
    var handler: (@MainActor (String) async throws -> UserProfile?)?
    private(set) var requestedIDs: [String] = []

    func findByID(_ userID: String) async throws -> UserProfile? {
        requestedIDs.append(userID)
        if let error { throw error }
        if let handler { return try await handler(userID) }
        return profiles[userID]
    }
    func isUsernameAvailable(_ username: String) async throws -> Bool { true }
    func findByUsername(_ username: String) async throws -> UserProfile? {
        if let usernameHandler { return try await usernameHandler(username) }
        return profiles.values.first { $0.username == username }
    }
    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] {
        Array(profiles.values.map(\.username).filter { $0.hasPrefix(prefix) }.sorted().prefix(limit))
    }
    func save(_ profile: UserProfile) async throws { profiles[profile.id] = profile }
    func deleteProfile(for userID: String) async throws { profiles[userID] = nil }
    func updateBiography(_ biography: String, for userID: String) async throws {
        if let updateError { throw updateError }
        guard let profile = profiles[userID] else { return }
        profiles[userID] = UserProfile(
            id: profile.id,
            username: profile.username,
            createdAt: profile.createdAt,
            bio: biography,
            photoURL: profile.photoURL,
            locationCell: profile.locationCell
        )
    }
    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {
        if let updateError { throw updateError }
        guard let profile = profiles[userID] else { return }
        profiles[userID] = UserProfile(
            id: profile.id,
            username: profile.username,
            createdAt: profile.createdAt,
            bio: profile.bio,
            photoURL: photoURL,
            locationCell: profile.locationCell
        )
    }
    func updateLocationCell(_ locationCell: String, for userID: String) async throws {
        guard let profile = profiles[userID] else { return }
        profiles[userID] = UserProfile(
            id: profile.id,
            username: profile.username,
            createdAt: profile.createdAt,
            bio: profile.bio,
            photoURL: profile.photoURL,
            locationCell: locationCell
        )
    }
}

@MainActor
final class FeedTestFriendshipRepository: FriendshipRepository {
    var friendships: [Friendship] = []
    func acceptedFriendships(for userID: String) async throws -> [Friendship] { friendships }
    func incomingRequests(for userID: String) async throws -> [Friendship] { [] }
    func isBlocked(between userID: String, and otherUserID: String) async throws -> Bool { false }
    func sendRequest(from requesterID: String, to recipientID: String) async throws {}
    func removeFriendship(between userID: String, and friendID: String) async throws {}
    func deleteFriendships(for userID: String) async throws {}
    func deleteBlocks(for userID: String) async throws {}
    func blockUser(_ blockedUserID: String, by blockerID: String) async throws {}
    func blockedUserIDs(for userID: String) async throws -> [String] { [] }
    func unblockUser(_ blockedUserID: String, by blockerID: String) async throws {}
    func respond(to friendshipID: String, by userID: String, with decision: FriendRequestDecision) async throws {}
    func observeFriendships(for userID: String) -> AsyncThrowingStream<[Friendship], Error> {
        AsyncThrowingStream { $0.finish() }
    }
}

// Permite terminar las peticiones en cualquier orden, sin esperar a la red ni usar sleep.
@MainActor
final class FeedLoadGate {
    var onStarted: (() -> Void)?
    private var pending: [UUID: CheckedContinuation<[Caprice], Error>] = [:]
    var pendingRequestIDs: [UUID] { Array(pending.keys) }

    func load() async throws -> [Caprice] {
        let requestID = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                pending[requestID] = continuation
                onStarted?()
            }
        } onCancel: {
            Task { @MainActor in
                self.pending.removeValue(forKey: requestID)?.resume(throwing: CancellationError())
            }
        }
    }

    func finish(_ requestID: UUID) {
        pending.removeValue(forKey: requestID)?.resume(returning: [])
    }
}

@MainActor
final class FeedTestClock {
    var date = Date(timeIntervalSince1970: 1_000)
}

@MainActor
struct FeedFixture {
    let caprices = FeedTestCapriceRepository()
    let profiles = FeedTestProfileRepository()
    let friendships = FeedTestFriendshipRepository()
    let session = TestVotingSession(userID: "viewer")

    init(friendCount: Int = 1) {
        for number in 1...max(1, friendCount) where friendCount > 0 {
            let id = "friend-\(number)"
            profiles.profiles[id] = UserProfile(id: id, username: id, createdAt: Date(timeIntervalSince1970: 1))
            friendships.friendships.append(Friendship(
                id: "relationship-\(number)", memberIDs: ["viewer", id], requestedBy: id,
                status: .accepted, createdAt: Date(timeIntervalSince1970: 1), updatedAt: Date(timeIntervalSince1970: 1)
            ))
        }
    }

    func useCase() -> GetFriendsCapricesUseCase {
        GetFriendsCapricesUseCase(
            loadFriendsUseCase: LoadIncomingFriendRequestsUseCase(
                friendshipReadRepository: friendships,
                userBlockRepository: friendships,
                userProfileRepository: profiles
            ),
            getCapricesUseCase: GetCapricesUseCase(repository: caprices)
        )
    }

    func viewModel() -> CapriceFeedViewModel {
        CapriceFeedViewModel(
            getFriendsCapricesUseCase: useCase(),
            locationRepository: FeedTestLocationRepository(),
            userProfileRepository: profiles,
            currentUserIDProvider: { session.userID }
        )
    }

    static func caprice(id: String = "caprice-1", authorID: String = "friend-1", timestamp: Int64 = 1) -> Caprice {
        Caprice(id: id, userID: authorID, type: "Compra", question: "¿Me compro zapatos?", answer1: "Sí", answer2: "No", timestamp: timestamp)
    }
}

@MainActor
final class FeedTestLocationRepository: DeviceLocationRepository {
    var authorizationStatus: DeviceLocationAuthorizationStatus = .notDetermined
    func currentApproximateLocation() async throws -> ApproximateLocation {
        throw DeviceLocationError.permissionDenied
    }
}
