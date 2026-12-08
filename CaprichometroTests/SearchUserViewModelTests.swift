import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class SearchUserViewModelTests: XCTestCase {
    func testSecondInvitationSearchKeepsItsResultWhenFirstReplyArrivesLater() async {
        let profiles = FeedTestProfileRepository()
        var pending: [String: CheckedContinuation<UserProfile?, Error>] = [:]
        profiles.usernameHandler = { username in
            try await withCheckedThrowingContinuation { pending[username] = $0 }
        }
        let model = makeModel(profiles: profiles)
        model.username = "alice"
        let first = Task { await model.search() }
        while pending["alice"] == nil { await Task.yield() }
        model.username = "bob"
        let second = Task { await model.search() }
        while pending["bob"] == nil { await Task.yield() }
        pending.removeValue(forKey: "bob")?.resume(returning: profile("bob"))
        await second.value
        pending.removeValue(forKey: "alice")?.resume(returning: profile("alice"))
        await first.value
        XCTAssertEqual(model.result?.username, "bob")
        XCTAssertFalse(model.isSearching)
        XCTAssertNil(model.errorMessage)
    }

    func testFirstSearchFinishingDoesNotClearLoadingOrPublishWhileSecondIsPending() async {
        let profiles = FeedTestProfileRepository()
        var pending: [String: CheckedContinuation<UserProfile?, Error>] = [:]
        profiles.usernameHandler = { username in
            try await withCheckedThrowingContinuation { pending[username] = $0 }
        }
        let model = makeModel(profiles: profiles)
        model.username = "alice"
        let first = Task { await model.search() }
        while pending["alice"] == nil { await Task.yield() }
        model.username = "bob"
        let second = Task { await model.search() }
        while pending["bob"] == nil { await Task.yield() }
        pending.removeValue(forKey: "alice")?.resume(throwing: TestFailure.expected)
        await first.value
        XCTAssertTrue(model.isSearching)
        XCTAssertNil(model.result)
        XCTAssertNil(model.errorMessage)
        pending.removeValue(forKey: "bob")?.resume(returning: profile("bob"))
        await second.value
        XCTAssertEqual(model.result?.username, "bob")
    }

    private func makeModel(profiles: FeedTestProfileRepository) -> SearchUserViewModel {
        SearchUserViewModel(
            searchUserByUsernameUseCase: SearchUserByUsernameUseCase(userProfileRepository: profiles),
            suggestUsernamesByPrefixUseCase: SuggestUsernamesByPrefixUseCase(userProfileRepository: profiles),
            sendFriendRequestUseCase: SendFriendRequestUseCase(friendshipMutationRepository: FeedTestFriendshipRepository()),
            currentUserIDProvider: { "viewer" }
        )
    }

    private func profile(_ username: String) -> UserProfile {
        UserProfile(id: username, username: username, createdAt: Date(timeIntervalSince1970: 1))
    }
}
