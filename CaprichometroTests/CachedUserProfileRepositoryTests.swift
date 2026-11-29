import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class CachedUserProfileRepositoryTests: XCTestCase {
    func testRepeatedReadUsesMemoryUntilSixtySecondsHavePassed() async throws {
        let base = FeedTestProfileRepository()
        let first = profile(bio: "First bio")
        base.profiles[first.id] = first
        let clock = FeedTestClock()
        let repository = CachedUserProfileRepository(repository: base, currentUserIDProvider: { "viewer" }, currentDate: { clock.date })
        let loaded = try await repository.findByID(first.id)
        clock.date.addTimeInterval(59)
        let cached = try await repository.findByID(first.id)
        XCTAssertEqual(loaded, first)
        XCTAssertEqual(cached, first)
        XCTAssertEqual(base.requestedIDs.count, 1)

        base.profiles[first.id] = profile(bio: "Updated bio")
        clock.date.addTimeInterval(1)
        let refreshed = try await repository.findByID(first.id)
        XCTAssertEqual(refreshed?.bio, "Updated bio")
        XCTAssertEqual(base.requestedIDs.count, 2)
    }

    func testChangingSessionDoesNotReuseAnotherAccountsCache() async throws {
        let base = FeedTestProfileRepository()
        base.profiles["friend-1"] = profile()
        let session = TestVotingSession(userID: "first-viewer")
        let repository = CachedUserProfileRepository(repository: base, currentUserIDProvider: { session.userID })
        _ = try await repository.findByID("friend-1")
        session.userID = "second-viewer"
        _ = try await repository.findByID("friend-1")
        XCTAssertEqual(base.requestedIDs.count, 2)
    }

    func testMissingProfileIsNotCached() async throws {
        let base = FeedTestProfileRepository()
        let repository = CachedUserProfileRepository(repository: base, currentUserIDProvider: { "viewer" })
        let missing = try await repository.findByID("friend-1")
        XCTAssertNil(missing)
        base.profiles["friend-1"] = profile()
        let created = try await repository.findByID("friend-1")
        XCTAssertNotNil(created)
        XCTAssertEqual(base.requestedIDs.count, 2)
    }

    func testReadErrorIsPropagatedAndDoesNotPoisonCache() async throws {
        let base = FeedTestProfileRepository()
        base.error = TestFailure.expected
        let repository = CachedUserProfileRepository(repository: base, currentUserIDProvider: { "viewer" })
        do {
            _ = try await repository.findByID("friend-1")
            XCTFail("Expected read failure")
        } catch { XCTAssertTrue(error is TestFailure) }
        base.error = nil
        base.profiles["friend-1"] = profile()
        let loaded = try await repository.findByID("friend-1")
        XCTAssertNotNil(loaded)
        XCTAssertEqual(base.requestedIDs.count, 2)
    }

    func testBiographyWriteUpdatesCachedProfileAndPreservesIdentity() async throws {
        let base = FeedTestProfileRepository()
        let original = profile()
        base.profiles[original.id] = original
        let repository = CachedUserProfileRepository(repository: base, currentUserIDProvider: { "viewer" })
        _ = try await repository.findByID(original.id)
        try await repository.updateBiography("New bio", for: original.id)
        let updated = try await repository.findByID(original.id)
        XCTAssertEqual(updated?.bio, "New bio")
        XCTAssertEqual(updated?.username, original.username)
        XCTAssertEqual(updated?.createdAt, original.createdAt)
        XCTAssertEqual(base.requestedIDs.count, 1)
    }

    func testSavingProfileUpdatesCacheAndDeletingProfileInvalidatesIt() async throws {
        let base = FeedTestProfileRepository()
        let repository = CachedUserProfileRepository(repository: base, currentUserIDProvider: { "viewer" })
        try await repository.save(profile())
        let saved = try await repository.findByID("friend-1")
        XCTAssertNotNil(saved)
        XCTAssertTrue(base.requestedIDs.isEmpty)
        try await repository.deleteProfile(for: "friend-1")
        let deleted = try await repository.findByID("friend-1")
        XCTAssertNil(deleted)
        XCTAssertEqual(base.requestedIDs.count, 1)
    }

    func testSessionChangeDuringReadDiscardsResponse() async {
        let base = FeedTestProfileRepository()
        let session = TestVotingSession(userID: "viewer")
        base.handler = { _ in
            session.userID = "another-viewer"
            return self.profile()
        }
        let repository = CachedUserProfileRepository(repository: base, currentUserIDProvider: { session.userID })
        do {
            _ = try await repository.findByID("friend-1")
            XCTFail("Expected cancellation after account change")
        } catch { XCTAssertTrue(error is CancellationError) }
    }

    private func profile(bio: String = "") -> UserProfile {
        UserProfile(id: "friend-1", username: "friend_1", createdAt: Date(timeIntervalSince1970: 1), bio: bio)
    }
}
