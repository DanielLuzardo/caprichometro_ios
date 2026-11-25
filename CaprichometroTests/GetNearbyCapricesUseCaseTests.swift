import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class GetNearbyCapricesUseCaseTests: XCTestCase {
    func testExcludesOutgoingAndIncomingBlockedAuthors() async throws {
        let nearbyRepository = TestNearbyCapriceRepository()
        let profileRepository = FeedTestProfileRepository()
        let friendshipRepository = ConfigurableBlockFriendshipRepository()
        let locationRepository = FixedLocationRepository()

        let cell = try NearbyCellGrid.cellID(for: ApproximateLocation(latitude: 28.12, longitude: -15.43))
        nearbyRepository.caprices = [
            Caprice(id: "c-self", userID: "viewer", type: "Compra", question: "Propia", answer1: "Sí", answer2: "No", timestamp: 100, nearbyCell: cell),
            Caprice(id: "c-outgoing", userID: "outgoing-blocked", type: "Compra", question: "Saliente", answer1: "Sí", answer2: "No", timestamp: 200, nearbyCell: cell),
            Caprice(id: "c-incoming", userID: "incoming-blocked", type: "Compra", question: "Entrante", answer1: "Sí", answer2: "No", timestamp: 300, nearbyCell: cell),
            Caprice(id: "c-visible", userID: "allowed-author", type: "Compra", question: "Visible", answer1: "Sí", answer2: "No", timestamp: 400, nearbyCell: cell)
        ]

        profileRepository.profiles["outgoing-blocked"] = UserProfile(id: "outgoing-blocked", username: "out", createdAt: Date(timeIntervalSince1970: 1))
        profileRepository.profiles["incoming-blocked"] = UserProfile(id: "incoming-blocked", username: "inc", createdAt: Date(timeIntervalSince1970: 1))
        profileRepository.profiles["allowed-author"] = UserProfile(id: "allowed-author", username: "ok", createdAt: Date(timeIntervalSince1970: 1))

        friendshipRepository.outgoingBlockedIDs = ["outgoing-blocked"]
        friendshipRepository.bidirectionalBlockedPairs = [Set(["viewer", "incoming-blocked"])]

        let useCase = GetNearbyCapricesUseCase(
            capriceRepository: nearbyRepository,
            userProfileRepository: profileRepository,
            locationRepository: locationRepository,
            friendshipRepository: friendshipRepository
        )

        var collectedCandidates: [NearbyCapriceCandidate] = []
        try await useCase.observeCandidates(userID: "viewer") { candidates, _, isComplete, _ in
            if isComplete { collectedCandidates = candidates }
        }
        XCTAssertEqual(collectedCandidates.map(\.id), ["c-visible", "c-incoming"])

        let hydrated = try await useCase.hydrateCandidates(collectedCandidates, for: "viewer")
        XCTAssertEqual(hydrated.map(\.id), ["c-visible"])

        let executed = try await useCase.execute(userID: "viewer")
        XCTAssertEqual(executed.map(\.id), ["c-visible"])
    }

    func testPropagatesBlockedUserIDsFailure() async {
        let nearbyRepository = TestNearbyCapriceRepository()
        let profileRepository = FeedTestProfileRepository()
        let friendshipRepository = ConfigurableBlockFriendshipRepository()
        friendshipRepository.blockedIDsError = TestFailure.expected

        let useCase = GetNearbyCapricesUseCase(
            capriceRepository: nearbyRepository,
            userProfileRepository: profileRepository,
            locationRepository: FixedLocationRepository(),
            friendshipRepository: friendshipRepository
        )

        do {
            try await useCase.observeCandidates(userID: "viewer") { _, _, _, _ in }
            XCTFail("Expected block query failure")
        } catch {
            XCTAssertTrue(error is TestFailure)
        }
    }

    func testGetCapriceMediaUseCaseValidatesIDAndClearsCache() async throws {
        let mediaRepository = TestCapriceMediaRepository()
        mediaRepository.urls["cap-1"] = "data:image/webp;base64,abc"
        let useCase = GetCapriceMediaUseCase(repository: mediaRepository)

        let empty = try await useCase.execute(capriceID: "   ")
        XCTAssertNil(empty)
        XCTAssertTrue(mediaRepository.requestedIDs.isEmpty)

        let loaded = try await useCase.execute(capriceID: "cap-1")
        XCTAssertEqual(loaded, "data:image/webp;base64,abc")
        XCTAssertEqual(mediaRepository.requestedIDs, ["cap-1"])

        useCase.clearCache()
        XCTAssertEqual(mediaRepository.clearCallCount, 1)
    }

    func testUpdateBiographyRejectsOverMaxLength() async throws {
        let profiles = FeedTestProfileRepository()
        profiles.profiles["u1"] = UserProfile(id: "u1", username: "dani", createdAt: Date())
        let useCase = UpdateUserBiographyUseCase(repository: profiles)

        try await useCase.execute(userID: "u1", biography: String(repeating: "b", count: 160))
        XCTAssertEqual(profiles.profiles["u1"]?.bio.count, 160)

        do {
            try await useCase.execute(userID: "u1", biography: String(repeating: "b", count: 161))
            XCTFail("Expected biographyTooLong")
        } catch let error as UpdateUserBiographyError {
            guard case .biographyTooLong = error else {
                XCTFail("Unexpected error: \(error)")
                return
            }
        }
    }
}

@MainActor
private final class TestNearbyCapriceRepository: NearbyCapriceRepository {
    var caprices: [Caprice] = []

    func getDiscoverableCaprices() async throws -> [Caprice] { caprices }

    func streamDiscoverableCaprices(
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        try await onBatch(NearbyCapriceBatch(caprices: caprices, isFromCache: false, isComplete: true))
    }
}

@MainActor
private final class ConfigurableBlockFriendshipRepository: FriendshipRepository {
    var outgoingBlockedIDs: [String] = []
    var bidirectionalBlockedPairs: Set<Set<String>> = []
    var blockedIDsError: Error?

    func blockedUserIDs(for userID: String) async throws -> [String] {
        if let blockedIDsError { throw blockedIDsError }
        return outgoingBlockedIDs
    }

    func isBlocked(between userID: String, and otherUserID: String) async throws -> Bool {
        bidirectionalBlockedPairs.contains([userID, otherUserID])
    }

    func sendRequest(from requesterID: String, to recipientID: String) async throws {}
    func incomingRequests(for userID: String) async throws -> [Friendship] { [] }
    func acceptedFriendships(for userID: String) async throws -> [Friendship] { [] }
    func observeFriendships(for userID: String) -> AsyncThrowingStream<[Friendship], Error> { AsyncThrowingStream { $0.finish() } }
    func removeFriendship(between userID: String, and friendID: String) async throws {}
    func deleteFriendships(for userID: String) async throws {}
    func deleteBlocks(for userID: String) async throws {}
    func blockUser(_ blockedUserID: String, by blockerID: String) async throws {}
    func unblockUser(_ blockedUserID: String, by blockerID: String) async throws {}
    func respond(to friendshipID: String, by userID: String, with decision: FriendRequestDecision) async throws {}
}

@MainActor
private final class FixedLocationRepository: DeviceLocationRepository {
    var authorizationStatus: DeviceLocationAuthorizationStatus { .authorized }
    func currentApproximateLocation() async throws -> ApproximateLocation {
        try ApproximateLocation(latitude: 28.12, longitude: -15.43)
    }
}

@MainActor
private final class TestCapriceMediaRepository: CapriceMediaRepository {
    var urls: [String: String] = [:]
    private(set) var requestedIDs: [String] = []
    private(set) var clearCallCount = 0

    func getCapriceImageURL(capriceID: String) async throws -> String? {
        requestedIDs.append(capriceID)
        return urls[capriceID]
    }

    func clearCache() {
        clearCallCount += 1
    }
}
