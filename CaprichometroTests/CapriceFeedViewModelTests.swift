import XCTest
@testable import Caprichometro

@MainActor
final class CapriceFeedViewModelTests: XCTestCase {
    func testReturningToHomeReusesLoadedFeed() async {
        let fixture = FeedFixture()
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice()]
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertEqual(fixture.caprices.requestedUsers.count, 1)
        XCTAssertEqual(viewModel.items.count, 1)
        XCTAssertTrue(viewModel.hasLoadedFeed)
    }

    func testConfirmedEmptyFeedIsAlsoReused() async {
        let fixture = FeedFixture()
        let viewModel = fixture.viewModel()
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertEqual(fixture.caprices.requestedUsers.count, 1)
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
        XCTAssertEqual(fixture.caprices.requestedUsers.count, 2)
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

    func testCancelledInitialLoadDoesNotPreventRetry() async {
        let fixture = FeedFixture()
        let gate = FeedLoadGate()
        let started = expectation(description: "Request started")
        gate.onStarted = { _ in started.fulfill() }
        fixture.caprices.handler = { try await gate.load($0) }
        let viewModel = fixture.viewModel()
        let task = Task { await viewModel.loadIfNeeded(friendIDs: ["friend-1"]) }
        await fulfillment(of: [started], timeout: 2)
        task.cancel()
        await task.value
        XCTAssertFalse(viewModel.hasLoadedFeed)
        XCTAssertNil(viewModel.errorMessage)

        fixture.caprices.handler = nil
        fixture.caprices.caprices["friend-1"] = [FeedFixture.caprice()]
        await viewModel.loadIfNeeded(friendIDs: ["friend-1"])
        XCTAssertEqual(viewModel.items.count, 1)
    }
}
