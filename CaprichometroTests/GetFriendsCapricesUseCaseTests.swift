import XCTest
@testable import Caprichometro

@MainActor
final class GetFriendsCapricesUseCaseTests: XCTestCase {
    func testStartsFourRequestsBeforeWaitingAndSchedulesRemainingFriendAsOneFinishes() async throws {
        let fixture = FeedFixture(friendCount: 5)
        let gate = FeedLoadGate()
        let firstFour = expectation(description: "Four concurrent requests")
        firstFour.expectedFulfillmentCount = 4
        let fifth = expectation(description: "Fifth request started after a free slot")
        gate.onStarted = { _ in
            if fixture.caprices.requestedUsers.count <= 4 { firstFour.fulfill() }
            else { fifth.fulfill() }
        }
        fixture.caprices.handler = { try await gate.load($0) }
        let task = Task { try await fixture.useCase().execute(userID: "viewer", limit: 20) }
        defer { task.cancel() }
        await fulfillment(of: [firstFour], timeout: 2)
        XCTAssertEqual(fixture.caprices.requestedUsers.count, 4)
        XCTAssertEqual(gate.pendingIDs.count, 4)

        if let first = gate.pendingIDs.first { gate.finish(first) }
        await fulfillment(of: [fifth], timeout: 2)
        XCTAssertEqual(fixture.caprices.requestedUsers.count, 5)
        XCTAssertEqual(gate.pendingIDs.count, 4)
        for id in gate.pendingIDs { gate.finish(id) }
        let result = try await task.value
        XCTAssertTrue(result.isEmpty)
        XCTAssertEqual(fixture.caprices.requestedLimits, [20, 20, 20, 20, 20])
    }

    func testMergesFriendsAndReturnsNewestItemsWithGlobalLimit() async throws {
        let fixture = FeedFixture(friendCount: 2)
        fixture.caprices.caprices = [
            "friend-1": [FeedFixture.caprice(id: "old", timestamp: 1), FeedFixture.caprice(id: "newest", timestamp: 30)],
            "friend-2": [FeedFixture.caprice(id: "middle", authorID: "friend-2", timestamp: 20)]
        ]
        let items = try await fixture.useCase().execute(userID: "viewer", limit: 2)
        XCTAssertEqual(items.map(\.id), ["newest", "middle"])
        XCTAssertEqual(items.map(\.author.id), ["friend-1", "friend-2"])
    }

    func testZeroLimitDoesNotQueryCaprices() async throws {
        let fixture = FeedFixture()
        let result = try await fixture.useCase().execute(userID: "viewer", limit: 0)
        XCTAssertTrue(result.isEmpty)
        XCTAssertTrue(fixture.caprices.requestedUsers.isEmpty)
    }

    func testRepositoryFailureIsNotConvertedIntoAnEmptyFeed() async {
        let fixture = FeedFixture()
        fixture.caprices.error = TestFailure.expected
        do {
            _ = try await fixture.useCase().execute(userID: "viewer", limit: 20)
            XCTFail("Expected the repository error")
        } catch { XCTAssertTrue(error is TestFailure) }
    }

    func testCancellingParentCancelsAllPendingRequests() async {
        let fixture = FeedFixture(friendCount: 3)
        let gate = FeedLoadGate()
        let started = expectation(description: "Requests started")
        started.expectedFulfillmentCount = 3
        gate.onStarted = { _ in started.fulfill() }
        fixture.caprices.handler = { try await gate.load($0) }
        let task = Task { try await fixture.useCase().execute(userID: "viewer", limit: 20) }
        await fulfillment(of: [started], timeout: 2)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertTrue(gate.pendingIDs.isEmpty)
    }
}
