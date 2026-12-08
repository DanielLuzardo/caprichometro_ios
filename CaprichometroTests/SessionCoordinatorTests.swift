import XCTest
@testable import Caprichometro

@MainActor
final class SessionCoordinatorTests: XCTestCase {
    func testInitialSessionResolutionDoesNotReportAccountChange() {
        let coordinator = SessionCoordinator()

        XCTAssertNil(coordinator.resolveSession(userID: "user-a"))
        XCTAssertEqual(coordinator.currentUserID, "user-a")
        XCTAssertTrue(coordinator.hasResolvedSession)
    }

    func testAccountChangeReturnsPreviousUserAndResetsStartupState() {
        let coordinator = SessionCoordinator()
        _ = coordinator.resolveSession(userID: "user-a")
        coordinator.markStartupReady(userID: "user-a")

        let transition = coordinator.resolveSession(userID: "user-b")

        XCTAssertEqual(transition?.previousUserID, "user-a")
        XCTAssertEqual(coordinator.currentUserID, "user-b")
        XCTAssertNil(coordinator.startupReadyUserID)
    }

    func testRepeatedSameUserDoesNotCreateAnotherTransition() {
        let coordinator = SessionCoordinator()
        _ = coordinator.resolveSession(userID: "user-a")

        XCTAssertNil(coordinator.resolveSession(userID: "user-a"))
    }

    func testStartupRunsOnceForEachUserAndFriendSet() async {
        let coordinator = SessionCoordinator()
        _ = coordinator.resolveSession(userID: "user-a")
        var starts = 0

        await coordinator.startFriendsFeed(userID: "user-a", friends: [friend("friend-2"), friend("friend-1")]) {
            starts += 1
        }
        await coordinator.startFriendsFeed(userID: "user-a", friends: [friend("friend-1"), friend("friend-2")]) {
            starts += 1
        }
        await coordinator.startFriendsFeed(userID: "user-a", friends: [friend("friend-1")]) {
            starts += 1
        }

        XCTAssertEqual(starts, 2)
    }

    func testRecoveryWaitsForStartupAndRejectsStaleAccount() async {
        let coordinator = SessionCoordinator()
        _ = coordinator.resolveSession(userID: "user-a")
        var recoveries = 0

        await coordinator.runSessionRecovery(userID: "user-a", appIsActive: true) {
            recoveries += 1
        }
        coordinator.markStartupReady(userID: "user-a")
        _ = coordinator.resolveSession(userID: "user-b")
        await coordinator.runSessionRecovery(userID: "user-a", appIsActive: true) {
            recoveries += 1
        }

        XCTAssertEqual(recoveries, 0)
    }

    func testRecoveryOnlyRunsForActiveAppAfterStartup() async {
        let coordinator = SessionCoordinator()
        _ = coordinator.resolveSession(userID: "user-a")
        coordinator.markStartupReady(userID: "user-a")
        var recoveries = 0

        await coordinator.runSessionRecovery(userID: "user-a", appIsActive: false) {
            recoveries += 1
        }
        await coordinator.runSessionRecovery(userID: "user-a", appIsActive: true) {
            recoveries += 1
        }

        XCTAssertEqual(recoveries, 1)
    }

    private func friend(_ id: String) -> UserProfile {
        UserProfile(id: id, username: id, createdAt: .distantPast)
    }
}
