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
            userBlockRepository: friendshipRepository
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
            userBlockRepository: friendshipRepository
        )

        do {
            try await useCase.observeCandidates(userID: "viewer") { _, _, _, _ in }
            XCTFail("Expected block query failure")
        } catch {
            XCTAssertTrue(error is TestFailure)
        }
    }

    func testNextCandidatePageUsesAndPropagatesRepositoryCursor() async throws {
        let location = try ApproximateLocation(latitude: 28.12, longitude: -15.43)
        let cell = NearbyCellGrid.cellID(for: location)
        let repository = TestNearbyCapriceRepository()
        repository.initialBatch = NearbyCapriceBatch(
            caprices: [
                Caprice(id: "first", userID: "author-1", type: "Compra", question: "Primera duda", answer1: "Sí", answer2: "No", timestamp: 200, nearbyCell: cell)
            ],
            isFromCache: false,
            isComplete: false,
            nextPageToken: "cursor-1"
        )
        repository.pages["cursor-1"] = NearbyCapriceBatch(
            caprices: [
                Caprice(id: "second", userID: "author-2", type: "Compra", question: "Segunda duda", answer1: "Sí", answer2: "No", timestamp: 100, nearbyCell: cell)
            ],
            isFromCache: false,
            isComplete: false,
            nextPageToken: "cursor-2"
        )
        let profiles = FeedTestProfileRepository()
        profiles.profiles["author-1"] = UserProfile(id: "author-1", username: "one", createdAt: Date())
        profiles.profiles["author-2"] = UserProfile(id: "author-2", username: "two", createdAt: Date())
        let useCase = GetNearbyCapricesUseCase(
            capriceRepository: repository,
            userProfileRepository: profiles,
            locationRepository: FixedLocationRepository()
        )

        var firstPageRequest: NearbyCapricePageRequest?
        try await useCase.observeCandidates(userID: "viewer") { _, _, _, request in
            firstPageRequest = request
        }
        let request = try XCTUnwrap(firstPageRequest)
        let nextPage = try await useCase.loadNextCandidates(userID: "viewer", pageRequest: request)

        XCTAssertEqual(repository.requestedPageTokens, ["cursor-1"])
        XCTAssertEqual(nextPage.candidates.map(\.id), ["second"])
        XCTAssertEqual(nextPage.nextPageRequest?.repositoryToken, "cursor-2")
        XCTAssertFalse(nextPage.isComplete)
    }

    func testNextCandidatePageCanFinishAfterAnEmptyRepositoryPage() async throws {
        let location = try ApproximateLocation(latitude: 28.12, longitude: -15.43)
        let request = NearbyCapricePageRequest(
            viewerUserID: "viewer",
            location: location,
            blockedUserIDs: [],
            repositoryToken: "empty-cursor"
        )
        let repository = TestNearbyCapriceRepository()
        repository.pages["empty-cursor"] = NearbyCapriceBatch(
            caprices: [],
            isFromCache: false,
            isComplete: true
        )
        let useCase = GetNearbyCapricesUseCase(
            capriceRepository: repository,
            userProfileRepository: FeedTestProfileRepository(),
            locationRepository: FixedLocationRepository()
        )

        let page = try await useCase.loadNextCandidates(userID: "viewer", pageRequest: request)

        XCTAssertTrue(page.candidates.isEmpty)
        XCTAssertTrue(page.isComplete)
        XCTAssertEqual(repository.requestedPageTokens, ["empty-cursor"])
    }

    func testNearbyFeedLoadsTheNextPageWhenTheLastVisibleCandidateAppears() async throws {
        let location = try ApproximateLocation(latitude: 28.12, longitude: -15.43)
        let cell = NearbyCellGrid.cellID(for: location)
        let repository = TestNearbyCapriceRepository()
        repository.initialBatch = NearbyCapriceBatch(
            caprices: (0..<5).map { index in
                Caprice(
                    id: "nearby-\(index)",
                    userID: "author-\(index)",
                    type: "Compra",
                    question: "Duda \(index)",
                    answer1: "Sí",
                    answer2: "No",
                    timestamp: Int64(500 - index),
                    nearbyCell: cell
                )
            },
            isFromCache: false,
            isComplete: false,
            nextPageToken: "nearby-cursor"
        )
        repository.pages["nearby-cursor"] = NearbyCapriceBatch(
            caprices: [
                Caprice(
                    id: "nearby-next",
                    userID: "author-next",
                    type: "Compra",
                    question: "Siguiente duda",
                    answer1: "Sí",
                    answer2: "No",
                    timestamp: 100,
                    nearbyCell: cell
                )
            ],
            isFromCache: false,
            isComplete: true
        )
        let profiles = FeedTestProfileRepository()
        for index in 0..<5 {
            profiles.profiles["author-\(index)"] = UserProfile(
                id: "author-\(index)",
                username: "author\(index)",
                createdAt: Date()
            )
        }
        profiles.profiles["author-next"] = UserProfile(
            id: "author-next",
            username: "next",
            createdAt: Date()
        )
        let useCase = GetNearbyCapricesUseCase(
            capriceRepository: repository,
            userProfileRepository: profiles,
            locationRepository: FixedLocationRepository()
        )
        let viewModel = NearbyCapriceFeedViewModel(getNearbyCapricesUseCase: useCase)

        await viewModel.load(userID: "viewer")
        viewModel.loadNextPageIfNeeded(appearingCapriceID: "nearby-4")
        await waitForNearbyItems(6, in: viewModel)

        XCTAssertEqual(repository.requestedPageTokens, ["nearby-cursor"])
        XCTAssertEqual(Set(viewModel.items.map(\.id)), Set((0..<5).map { "nearby-\($0)" } + ["nearby-next"]))
        XCTAssertFalse(viewModel.isLoadingNextPage)
        XCTAssertTrue(viewModel.hasLoadedFeed)
    }

    func testNearbyFeedTreatsAnEmptyCompletedSnapshotAsLoaded() async throws {
        let repository = TestNearbyCapriceRepository()
        repository.initialBatch = NearbyCapriceBatch(
            caprices: [],
            isFromCache: false,
            isComplete: true
        )
        let viewModel = NearbyCapriceFeedViewModel(
            getNearbyCapricesUseCase: GetNearbyCapricesUseCase(
                capriceRepository: repository,
                userProfileRepository: FeedTestProfileRepository(),
                locationRepository: FixedLocationRepository()
            )
        )

        await viewModel.load(userID: "viewer")

        XCTAssertTrue(viewModel.hasLoadedFeed)
        XCTAssertTrue(viewModel.items.isEmpty)
        XCTAssertNil(viewModel.errorMessage)
    }

    private func waitForNearbyItems(_ count: Int, in viewModel: NearbyCapriceFeedViewModel) async {
        for _ in 0..<100 where viewModel.items.count < count {
            try? await Task.sleep(nanoseconds: 10_000_000)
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
    var initialBatch: NearbyCapriceBatch?
    var pages: [String: NearbyCapriceBatch] = [:]
    private(set) var requestedPageTokens: [String] = []

    func getDiscoverableCaprices() async throws -> [Caprice] { caprices }

    func streamDiscoverableCaprices(
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        try await onBatch(
            initialBatch ?? NearbyCapriceBatch(caprices: caprices, isFromCache: false, isComplete: true)
        )
    }

    func loadNextDiscoverableCapricePage(
        after pageToken: String,
        pageSize: Int
    ) async throws -> NearbyCapriceBatch {
        requestedPageTokens.append(pageToken)
        return pages[pageToken] ?? NearbyCapriceBatch(caprices: [], isFromCache: false, isComplete: true)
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
