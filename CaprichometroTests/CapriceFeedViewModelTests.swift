import XCTest
@testable import Caprichometro

@MainActor
private final class FeedTestReportRepository: CapriceReportRepository {
    private(set) var lastReportedID: String?
    private(set) var lastDetails: String?

    func reportCaprice(
        capriceID: String,
        capriceOwnerUserID: String,
        reporterUserID: String,
        reason: CapriceReportReason,
        details: String
    ) async throws {
        lastReportedID = capriceID
        lastDetails = details
    }

    func getReportedCapriceIDs(for reporterUserID: String) async throws -> Set<String> { [] }
    func cachedReportedCapriceIDs(for reporterUserID: String) -> Set<String> { [] }
}

@MainActor
final class CapriceFeedViewModelTests: XCTestCase {
    func testReturningToHomeReusesLoadedFeed() async {
        let fixture = FeedFixture()
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice()]
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertEqual(fixture.caprices.requestedBatches.count, 1)
        XCTAssertEqual(viewModel.items.count, 1)
        XCTAssertTrue(viewModel.hasLoadedFeed)
    }

    func testConfirmedEmptyFeedIsAlsoReused() async {
        let fixture = FeedFixture()
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertEqual(fixture.caprices.requestedBatches.count, 1)
        XCTAssertTrue(viewModel.hasLoadedFeed)
        XCTAssertTrue(viewModel.items.isEmpty)
    }

    func testManualRefreshFetchesAgainAndReplacesItems() async {
        let fixture = FeedFixture()
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice(id: "first")]
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice(id: "second")]
        await viewModel.load()
        XCTAssertEqual(fixture.caprices.requestedBatches.count, 2)
        XCTAssertEqual(viewModel.items.map(\.id), ["second"])
    }

    func testFriendshipChangeInvalidatesFeedIncludingRemovedFriends() async {
        let fixture = FeedFixture()
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice()]
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        fixture.friendships.friendships = []
        await viewModel.loadIfNeeded(friendIDs: [])
        XCTAssertTrue(viewModel.items.isEmpty)
        XCTAssertTrue(viewModel.hasLoadedFeed)
    }

    func testFailedInitialLoadCanRetryAndFailedRefreshKeepsConfirmedItems() async {
        let fixture = FeedFixture()
        fixture.caprices.error = TestFailure.expected
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertFalse(viewModel.hasLoadedFeed)
        XCTAssertNotNil(viewModel.errorMessage)
        fixture.caprices.error = nil
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice()]
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertTrue(viewModel.hasLoadedFeed)
        XCTAssertNil(viewModel.errorMessage)

        fixture.caprices.error = TestFailure.expected
        await viewModel.load()
        XCTAssertEqual(viewModel.items.map(\.id), ["caprice-1"])
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertFalse(viewModel.isLoading)
    }

    func testSigningOutClearsPreviousAccountsFeed() async {
        let fixture = FeedFixture()
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice()]
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        fixture.session.userID = nil
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertTrue(viewModel.items.isEmpty)
        XCTAssertFalse(viewModel.hasLoadedFeed)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testFeedRevealsTenInitiallyAndAddsTenWhenTheVisibleEndApproaches() async {
        let fixture = FeedFixture()
        fixture.caprices.caprices["friend-1"] = (0..<25).map {
            FeedFixture.caprice(id: String(format: "caprice-%02d", $0))
        }
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])

        await waitForItems(10, in: viewModel)
        XCTAssertEqual(viewModel.items.count, 10)

        viewModel.loadNextPageIfNeeded(appearingCapriceID: "caprice-04")
        await Task.yield()
        XCTAssertEqual(viewModel.items.count, 10)

        viewModel.loadNextPageIfNeeded(appearingCapriceID: "caprice-09")
        await waitForItems(20, in: viewModel)
        XCTAssertEqual(viewModel.items.count, 20)

        viewModel.loadNextPageIfNeeded(appearingCapriceID: "caprice-19")
        await waitForItems(25, in: viewModel)
        XCTAssertEqual(viewModel.items.count, 25)
    }

    private func waitForItems(_ count: Int, in viewModel: CapriceFeedViewModel) async {
        for _ in 0..<100 where viewModel.items.count < count {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testFeedReportRemovesCapriceLocallyAndTrimsDetails() async {
        let fixture = FeedFixture()
        let caprice = FeedFixture.caprice()
        fixture.caprices.caprices["friend-1"] = [caprice]
        let reportRepository = FeedTestReportRepository()
        let viewModel = CapriceFeedViewModel(
            getFriendsCapricesUseCase: fixture.useCase(),
            reportCapriceUseCase: ReportCapriceUseCase(repository: reportRepository),
            locationRepository: FeedTestLocationRepository(),
            userProfileRepository: fixture.profiles,
            currentUserIDProvider: { fixture.session.userID }
        )
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        let editedCaprice = Caprice(
            id: caprice.id,
            userID: caprice.userID,
            type: caprice.type,
            question: "¿Capricho editado?",
            answer1: caprice.answer1,
            answer2: caprice.answer2,
            timestamp: caprice.timestamp
        )
        viewModel.updateCapriceLocally(editedCaprice)
        XCTAssertEqual(viewModel.items.first?.caprice.question, "¿Capricho editado?")

        let reported = await viewModel.reportCaprice(
            caprice,
            reason: .spam,
            details: "  " + String(repeating: "x", count: 210) + "  "
        )

        XCTAssertTrue(reported)
        XCTAssertTrue(viewModel.items.isEmpty)
        XCTAssertEqual(reportRepository.lastReportedID, caprice.id)
        XCTAssertEqual(reportRepository.lastDetails?.count, 200)
    }

    func testCancelledInitialLoadDoesNotPreventRetry() async {
        let fixture = FeedFixture()
        let gate = FeedLoadGate()
        let started = expectation(description: "Request started")
        gate.onStarted = { started.fulfill() }
        fixture.caprices.batchHandler = gate.load
        let viewModel = fixture.viewModel()
        let task = Task { await viewModel.loadIfNeeded(friendIDs: ["friend-1"]) }
        await fulfillment(of: [started], timeout: 2)
        task.cancel()
        await task.value
        XCTAssertFalse(viewModel.hasLoadedFeed)
        XCTAssertNil(viewModel.errorMessage)

        fixture.caprices.batchHandler = nil
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice()]
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertEqual(viewModel.items.count, 1)
    }
}
