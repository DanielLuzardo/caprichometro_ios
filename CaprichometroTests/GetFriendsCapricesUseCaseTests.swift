import XCTest
@testable import Caprichometro

@MainActor
final class GetFriendsCapricesUseCaseTests: XCTestCase {
    func testLoadsFriendsInBatchesOfThirtyWithAtMostEightRequestsInFlight() async throws {
        let friendCount = 241
        let fixture = FeedFixture(friendCount: friendCount)
        let gate = FeedLoadGate()
        let firstEight = expectation(description: "Eight concurrent batch requests")
        firstEight.expectedFulfillmentCount = 8
        let ninth = expectation(description: "Ninth batch starts after a slot frees up")
        var startedCount = 0
        gate.onStarted = {
            startedCount += 1
            if startedCount <= 8 { firstEight.fulfill() }
            if startedCount == 9 { ninth.fulfill() }
        }
        fixture.caprices.batchHandler = gate.load
        let task = Task { try await fixture.useCase().execute(userID: "viewer", limit: 20) }
        defer { task.cancel() }
        await fulfillment(of: [firstEight], timeout: 5)
        XCTAssertEqual(fixture.caprices.requestedBatches.count, 8)
        XCTAssertEqual(gate.pendingRequestIDs.count, 8)
        guard gate.pendingRequestIDs.count == 8 else { return }

        let completedBatch = try XCTUnwrap(gate.pendingRequestIDs.first)
        gate.finish(completedBatch)
        await fulfillment(of: [ninth], timeout: 5)
        XCTAssertEqual(fixture.caprices.requestedBatches.count, 9)
        XCTAssertEqual(gate.pendingRequestIDs.count, 8)
        guard gate.pendingRequestIDs.count == 8 else { return }

        for requestID in gate.pendingRequestIDs { gate.finish(requestID) }
        let result = try await task.value
        XCTAssertTrue(result.isEmpty)
        let batches = fixture.caprices.requestedBatches
        XCTAssertEqual(batches.map(\.count), Array(repeating: 30, count: 8) + [1])
        XCTAssertEqual(batches.flatMap { $0 }.sorted(), (1...friendCount).map { "friend-\($0)" }.sorted())
        XCTAssertEqual(fixture.caprices.requestedBatchLimits, Array(repeating: 20, count: 9))
        XCTAssertTrue(fixture.caprices.requestedUsers.isEmpty)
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
        XCTAssertTrue(fixture.caprices.requestedBatches.isEmpty)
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

    func testCancellingParentCancelsAllPendingBatches() async {
        let fixture = FeedFixture(friendCount: 61)
        let gate = FeedLoadGate()
        let started = expectation(description: "Three batch requests started")
        started.expectedFulfillmentCount = 3
        gate.onStarted = { started.fulfill() }
        fixture.caprices.batchHandler = gate.load
        let task = Task { try await fixture.useCase().execute(userID: "viewer", limit: 20) }
        await fulfillment(of: [started], timeout: 5)
        XCTAssertEqual(gate.pendingRequestIDs.count, 3)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertTrue(gate.pendingRequestIDs.isEmpty)
    }
}
