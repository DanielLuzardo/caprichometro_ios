import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class DeleteAccountUseCaseParityTests: XCTestCase {
    func testDeleteAccountRejectsMissingIDAndChangedSessionBeforeCleanup() async {
        let emptyID = makeFixture()
        do {
            try await emptyID.useCase.execute(userID: "")
            XCTFail("Expected missing user ID")
        } catch DeleteAccountError.missingUserID {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(emptyID.recorder.steps.isEmpty)

        let changedSession = makeFixture()
        changedSession.auth.currentUserID = "another-user"
        do {
            try await changedSession.useCase.execute(userID: "owner")
            XCTFail("Expected session change")
        } catch DeleteAccountError.sessionChanged {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(changedSession.recorder.steps.isEmpty)
    }

    func testDeleteAccountRequiresRecentAuthenticationBeforeDeletingData() async {
        let fixture = makeFixture()
        fixture.auth.recentLoginError = TestFailure.expected

        do {
            try await fixture.useCase.execute(userID: "owner")
            XCTFail("Expected recent-login failure")
        } catch TestFailure.expected {
            XCTAssertEqual(fixture.recorder.steps, ["recent-login"])
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testDeleteAccountCleansDataInOrderBeforeDeletingAuthentication() async throws {
        let fixture = makeFixture()

        try await fixture.useCase.execute(userID: "owner")

        XCTAssertEqual(fixture.recorder.steps, [
            "recent-login", "caprices", "blocks", "friendships", "profile", "auth"
        ])
        XCTAssertNil(fixture.auth.currentUserID)
    }

    func testCapriceCleanupFailureStopsTheRemainingCascade() async {
        let fixture = makeFixture()
        fixture.recorder.failAt = "caprices"

        do {
            try await fixture.useCase.execute(userID: "owner")
            XCTFail("Expected cleanup failure")
        } catch DeleteAccountError.cleanupFailed(_) {
            XCTAssertEqual(fixture.recorder.steps, ["recent-login", "caprices"])
            XCTAssertEqual(fixture.auth.deleteAccountCallCount, 0)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testBlockCleanupFailureLeavesProfileAndAuthIntact() async {
        let fixture = makeFixture()
        fixture.recorder.failAt = "blocks"

        do {
            try await fixture.useCase.execute(userID: "owner")
            XCTFail("Expected cleanup failure")
        } catch DeleteAccountError.cleanupFailed(_) {
            XCTAssertEqual(fixture.recorder.steps, ["recent-login", "caprices", "blocks"])
            XCTAssertEqual(fixture.auth.deleteAccountCallCount, 0)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testSessionChangeDuringCleanupStopsFurtherDeletion() async {
        let fixture = makeFixture()
        fixture.profile.onDelete = { fixture.auth.currentUserID = "another-user" }

        do {
            try await fixture.useCase.execute(userID: "owner")
            XCTFail("Expected session change")
        } catch DeleteAccountError.cleanupFailed(let underlyingError) {
            guard let deletionError = underlyingError as? DeleteAccountError,
                  case .sessionChanged = deletionError else {
                XCTFail("Expected the session-change error to stop the cascade")
                return
            }
            XCTAssertEqual(fixture.recorder.steps, [
                "recent-login", "caprices", "blocks", "friendships", "profile"
            ])
            XCTAssertEqual(fixture.auth.deleteAccountCallCount, 0)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testAuthenticationDeletionFailureIsReportedAfterDataCleanup() async {
        let fixture = makeFixture()
        fixture.auth.deleteError = TestFailure.expected

        do {
            try await fixture.useCase.execute(userID: "owner")
            XCTFail("Expected authentication deletion failure")
        } catch DeleteAccountError.authenticationDeletionFailed(_) {
            XCTAssertEqual(fixture.recorder.steps, [
                "recent-login", "caprices", "blocks", "friendships", "profile", "auth"
            ])
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private func makeFixture() -> (
        useCase: DeleteAccountUseCase,
        recorder: DeletionRecorder,
        auth: DeletionAuthRepository,
        profile: DeletionProfileRepository
    ) {
        let recorder = DeletionRecorder()
        let auth = DeletionAuthRepository(recorder: recorder)
        let profile = DeletionProfileRepository(recorder: recorder)
        let friendships = DeletionFriendshipRepository(recorder: recorder)
        let blocks = DeletionBlockRepository(recorder: recorder)
        let caprices = DeletionCapriceRepository(recorder: recorder)
        let useCase = DeleteAccountUseCase(
            authRepository: auth,
            userProfileRepository: profile,
            friendshipMutationRepository: friendships,
            userBlockRepository: blocks,
            capriceRepository: caprices
        )
        return (useCase, recorder, auth, profile)
    }
}

@MainActor
private final class DeletionRecorder {
    private(set) var steps: [String] = []
    var failAt: String?

    func record(_ step: String) throws {
        steps.append(step)
        if failAt == step { throw TestFailure.expected }
    }
}

@MainActor
private final class DeletionAuthRepository: AuthRepository {
    let recorder: DeletionRecorder
    var currentUserID: String? = "owner"
    var recentLoginError: Error?
    var deleteError: Error?
    private(set) var deleteAccountCallCount = 0

    init(recorder: DeletionRecorder) { self.recorder = recorder }

    func ensureRecentLoginForDeletion(userID: String) async throws {
        try recorder.record("recent-login")
        if let recentLoginError { throw recentLoginError }
    }

    func deleteAccount(userID: String) async throws {
        deleteAccountCallCount += 1
        try recorder.record("auth")
        if let deleteError { throw deleteError }
        currentUserID = nil
    }

    func signIn(email: String, password: String) async throws {}
    func register(email: String, password: String) async throws -> String { "owner" }
    func signIn(provider: SocialProvider) async throws -> AuthenticatedUser {
        AuthenticatedUser(id: "owner", email: "owner@example.com", displayName: "Owner")
    }
    func signOut() throws { currentUserID = nil }
    func observeSession(_ onChange: @escaping @MainActor (Bool) -> Void) throws {}
    func stopObservingSession() {}
}

@MainActor
private final class DeletionProfileRepository: UserProfileRepository {
    let recorder: DeletionRecorder
    var onDelete: (@MainActor () -> Void)?

    init(recorder: DeletionRecorder) { self.recorder = recorder }

    func deleteProfile(for userID: String) async throws {
        try recorder.record("profile")
        onDelete?()
    }
    func isUsernameAvailable(_ username: String) async throws -> Bool { true }
    func findByUsername(_ username: String) async throws -> UserProfile? { nil }
    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] { [] }
    func save(_ profile: UserProfile) async throws {}
    func findByID(_ userID: String) async throws -> UserProfile? { nil }
    func updateBiography(_ biography: String, for userID: String) async throws {}
    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {}
    func updateLocationCell(_ locationCell: String, for userID: String) async throws {}
}

@MainActor
private final class DeletionFriendshipRepository: FriendshipMutationRepository {
    let recorder: DeletionRecorder
    init(recorder: DeletionRecorder) { self.recorder = recorder }
    func sendRequest(from requesterID: String, to recipientID: String) async throws {}
    func removeFriendship(between userID: String, and friendID: String) async throws {}
    func deleteFriendships(for userID: String) async throws { try recorder.record("friendships") }
    func respond(to friendshipID: String, by userID: String, with decision: FriendRequestDecision) async throws {}
}

@MainActor
private final class DeletionBlockRepository: UserBlockRepository {
    let recorder: DeletionRecorder
    init(recorder: DeletionRecorder) { self.recorder = recorder }
    func deleteBlocks(for userID: String) async throws { try recorder.record("blocks") }
    func blockUser(_ blockedUserID: String, by blockerID: String) async throws {}
    func blockedUserIDs(for userID: String) async throws -> [String] { [] }
    func unblockUser(_ blockedUserID: String, by blockerID: String) async throws {}
    func isBlocked(between userID: String, and otherUserID: String) async throws -> Bool { false }
}

@MainActor
private final class DeletionCapriceRepository: CapriceRepository {
    let recorder: DeletionRecorder
    init(recorder: DeletionRecorder) { self.recorder = recorder }
    func deleteCaprices(for userID: String) async throws { try recorder.record("caprices") }
    func save(_ caprice: Caprice) async throws -> String { caprice.id }
    func getCaprices(userID: String, limit: Int) async throws -> [Caprice] { [] }
}
