import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class FriendshipUseCasesParityTests: XCTestCase {
    func testSendFriendRequestDelegatesValidIDs() async throws {
        let repository = FriendshipParityRepository()
        let useCase = SendFriendRequestUseCase(friendshipMutationRepository: repository)

        try await useCase.execute(requesterID: "sender", recipientID: "receiver")

        XCTAssertEqual(repository.sentRequests.map { [$0.0, $0.1] }, [["sender", "receiver"]])
    }

    func testSendFriendRequestRejectsMissingIDsBeforeRepositoryCall() async {
        let repository = FriendshipParityRepository()
        let useCase = SendFriendRequestUseCase(friendshipMutationRepository: repository)

        do {
            try await useCase.execute(requesterID: "", recipientID: "receiver")
            XCTFail("Expected missingUserID")
        } catch is SendFriendRequestError {
            XCTAssertTrue(repository.sentRequests.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testSendFriendRequestRejectsSelfRequest() async {
        let repository = FriendshipParityRepository()
        let useCase = SendFriendRequestUseCase(friendshipMutationRepository: repository)

        do {
            try await useCase.execute(requesterID: "same", recipientID: "same")
            XCTFail("Expected cannotRequestYourself")
        } catch is SendFriendRequestError {
            XCTAssertTrue(repository.sentRequests.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testIncomingRequestsKeepsVisiblePendingRequestsNewestFirst() async throws {
        let repository = FriendshipParityRepository()
        let profiles = FeedTestProfileRepository()
        profiles.profiles["older"] = profile("older")
        profiles.profiles["newer"] = profile("newer")
        profiles.profiles["blocked"] = profile("blocked")
        repository.incoming = [
            friendship("older", members: ["viewer", "older"], requester: "older", status: .pending, time: 10),
            friendship("newer", members: ["newer", "viewer"], requester: "newer", status: .pending, time: 30),
            friendship("blocked", members: ["viewer", "blocked"], requester: "blocked", status: .pending, time: 40),
            friendship("accepted", members: ["viewer", "older"], requester: "older", status: .accepted, time: 50),
            friendship("self", members: ["viewer"], requester: "viewer", status: .pending, time: 60),
            friendship("unrelated", members: ["someone", "other"], requester: "someone", status: .pending, time: 70),
            friendship("missing-profile", members: ["viewer", "deleted"], requester: "deleted", status: .pending, time: 80)
        ]
        repository.blockedPairs = [["viewer", "blocked"]]
        let useCase = makeIncomingUseCase(repository: repository, profiles: profiles)

        let result = try await useCase.execute(for: "viewer")

        XCTAssertEqual(result.map { $0.friendshipID }, ["newer", "older"])
        XCTAssertEqual(result.map { $0.sender.id }, ["newer", "older"])
    }

    func testSendFriendRequestPropagatesRepositoryFailure() async {
        let repository = FriendshipParityRepository()
        repository.sendError = TestFailure.expected

        do {
            try await SendFriendRequestUseCase(friendshipMutationRepository: repository)
                .execute(requesterID: "sender", recipientID: "receiver")
            XCTFail("Expected repository failure")
        } catch TestFailure.expected {
            XCTAssertEqual(repository.sentRequests.count, 1)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testIncomingRequestLookupErrorIsPropagated() async {
        let repository = FriendshipParityRepository()
        repository.incomingError = TestFailure.expected
        let useCase = makeIncomingUseCase(repository: repository, profiles: FeedTestProfileRepository())

        do {
            _ = try await useCase.execute(for: "viewer")
            XCTFail("Expected the repository error")
        } catch TestFailure.expected {
            XCTAssertEqual(repository.incomingRequestCallCount, 1)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testIncomingRequestProfileLookupFailureIsPropagated() async {
        let repository = FriendshipParityRepository()
        let profiles = FeedTestProfileRepository()
        profiles.error = TestFailure.expected
        repository.incoming = [friendship(
            "request", members: ["viewer", "sender"], requester: "sender", status: .pending, time: 1
        )]

        do {
            _ = try await makeIncomingUseCase(repository: repository, profiles: profiles).execute(for: "viewer")
            XCTFail("Expected profile lookup failure")
        } catch TestFailure.expected {
            XCTAssertEqual(profiles.requestedIDs, ["sender"])
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testIncomingRequestBlockLookupFailureIsPropagated() async {
        let repository = FriendshipParityRepository()
        repository.isBlockedError = TestFailure.expected
        repository.incoming = [friendship(
            "request", members: ["viewer", "sender"], requester: "sender", status: .pending, time: 1
        )]
        let profiles = FeedTestProfileRepository()
        profiles.profiles["sender"] = profile("sender")

        do {
            _ = try await makeIncomingUseCase(repository: repository, profiles: profiles).execute(for: "viewer")
            XCTFail("Expected block lookup failure")
        } catch TestFailure.expected {
            XCTAssertTrue(profiles.requestedIDs.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testIncomingRequestsRejectEmptyUserID() async {
        let repository = FriendshipParityRepository()
        let useCase = makeIncomingUseCase(repository: repository, profiles: FeedTestProfileRepository())

        do {
            _ = try await useCase.execute(for: "")
            XCTFail("Expected missingUserID")
        } catch is LoadIncomingFriendRequestsError {
            XCTAssertEqual(repository.incomingRequestCallCount, 0)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testAcceptedFriendsAreDeduplicatedFilteredAndSorted() async throws {
        let repository = FriendshipParityRepository()
        let profiles = FeedTestProfileRepository()
        profiles.profiles["z-user"] = profile("zoe")
        profiles.profiles["a-user"] = profile("alice")
        profiles.profiles["blocked-user"] = profile("blocked")
        repository.accepted = [
            friendship("z", members: ["viewer", "z-user"], requester: "z-user", status: .accepted, time: 10),
            friendship("a", members: ["a-user", "viewer"], requester: "a-user", status: .accepted, time: 20),
            friendship("a-duplicate", members: ["viewer", "a-user"], requester: "viewer", status: .accepted, time: 30),
            friendship("blocked", members: ["viewer", "blocked-user"], requester: "blocked-user", status: .accepted, time: 40),
            friendship("deleted", members: ["viewer", "deleted-user"], requester: "deleted-user", status: .accepted, time: 50),
            friendship("pending", members: ["viewer", "z-user"], requester: "z-user", status: .pending, time: 60)
        ]
        repository.blockedPairs = [["viewer", "blocked-user"]]
        let useCase = makeIncomingUseCase(repository: repository, profiles: profiles)

        let result = try await useCase.friends(for: "viewer")

        XCTAssertEqual(result.map { $0.id }, ["a-user", "z-user"])
        XCTAssertEqual(result.map { $0.username }, ["alice", "zoe"])
        XCTAssertEqual(profiles.requestedIDs.filter { $0 == "a-user" }.count, 1)
    }

    func testAcceptedFriendshipLookupFailureIsPropagated() async {
        let repository = FriendshipParityRepository()
        repository.acceptedError = TestFailure.expected
        let useCase = makeIncomingUseCase(repository: repository, profiles: FeedTestProfileRepository())

        do {
            _ = try await useCase.friends(for: "viewer")
            XCTFail("Expected friendship lookup failure")
        } catch TestFailure.expected {
            XCTAssertEqual(repository.acceptedFriendshipsCallCount, 1)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testAcceptedFriendsSkipMalformedProfilesButPropagateOtherReadFailures() async {
        let repository = FriendshipParityRepository()
        repository.accepted = [
            friendship("broken", members: ["viewer", "broken"], requester: "viewer", status: .accepted, time: 1),
            friendship("good", members: ["viewer", "good"], requester: "viewer", status: .accepted, time: 2)
        ]
        let profiles = FeedTestProfileRepository()
        profiles.handler = { id in
            if id == "broken" { throw UserProfileRepositoryError.invalidUserProfileData }
            return UserProfile(id: id, username: id, createdAt: Date(timeIntervalSince1970: 1))
        }

        do {
            let friends = try await makeIncomingUseCase(repository: repository, profiles: profiles).friends(for: "viewer")
            XCTAssertEqual(friends.map { $0.id }, ["good"])
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let failingProfiles = FeedTestProfileRepository()
        failingProfiles.error = TestFailure.expected
        do {
            _ = try await makeIncomingUseCase(repository: repository, profiles: failingProfiles).friends(for: "viewer")
            XCTFail("Expected profile read failure")
        } catch TestFailure.expected {
            XCTAssertFalse(failingProfiles.requestedIDs.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testAcceptedFriendsRejectEmptyUserID() async {
        let repository = FriendshipParityRepository()
        let useCase = makeIncomingUseCase(repository: repository, profiles: FeedTestProfileRepository())

        do {
            _ = try await useCase.friends(for: "")
            XCTFail("Expected missingUserID")
        } catch is LoadIncomingFriendRequestsError {
            XCTAssertEqual(repository.acceptedFriendshipsCallCount, 0)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testRespondToFriendRequestDelegatesAcceptAndDecline() async throws {
        let repository = FriendshipParityRepository()
        let useCase = RespondToFriendRequestUseCase(friendshipMutationRepository: repository)

        try await useCase.execute(friendshipID: "request-1", userID: "viewer", decision: .accept)
        try await useCase.execute(friendshipID: "request-2", userID: "viewer", decision: .decline)

        XCTAssertEqual(repository.responses.map { $0.0 }, ["request-1", "request-2"])
        XCTAssertEqual(repository.responses.map { $0.2.status }, [.accepted, .declined])
    }

    func testRespondToFriendRequestRejectsMissingIDs() async {
        let repository = FriendshipParityRepository()
        let useCase = RespondToFriendRequestUseCase(friendshipMutationRepository: repository)

        do {
            try await useCase.execute(friendshipID: "", userID: "viewer", decision: .accept)
            XCTFail("Expected missingID")
        } catch is RespondToFriendRequestError {
            XCTAssertTrue(repository.responses.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testBlockAndUnblockDelegateValidIDs() async throws {
        let repository = FriendshipParityRepository()
        try await BlockUserUseCase(userBlockRepository: repository)
            .execute(blockerID: "viewer", blockedUserID: "friend")
        try await UnblockUserUseCase(userBlockRepository: repository)
            .execute(blockerID: "viewer", blockedUserID: "friend")

        XCTAssertEqual(repository.blocks.map { [$0.0, $0.1] }, [["viewer", "friend"]])
        XCTAssertEqual(repository.unblocks.map { [$0.0, $0.1] }, [["viewer", "friend"]])
    }

    func testBlockAndUnblockRejectSelfAndMissingIDs() async {
        let repository = FriendshipParityRepository()
        do {
            try await BlockUserUseCase(userBlockRepository: repository)
                .execute(blockerID: "viewer", blockedUserID: "viewer")
            XCTFail("Expected cannotBlockYourself")
        } catch BlockUserError.cannotBlockYourself {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            try await UnblockUserUseCase(userBlockRepository: repository)
                .execute(blockerID: "", blockedUserID: "friend")
            XCTFail("Expected missingUserID")
        } catch UnblockUserError.missingUserID {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            try await UnblockUserUseCase(userBlockRepository: repository)
                .execute(blockerID: "viewer", blockedUserID: "viewer")
            XCTFail("Expected cannotUnblockYourself")
        } catch UnblockUserError.cannotUnblockYourself {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertTrue(repository.blocks.isEmpty)
        XCTAssertTrue(repository.unblocks.isEmpty)
    }

    func testRemoveFriendRejectsMissingIDsBeforeRepositoryCall() async {
        let repository = FriendshipParityRepository()
        do {
            try await RemoveFriendUseCase(friendshipMutationRepository: repository)
                .execute(userID: "viewer", friendID: "")
            XCTFail("Expected missing user ID")
        } catch is RemoveFriendError {
            XCTAssertTrue(repository.removals.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testRemoveFriendDelegatesAndRejectsSelfRemoval() async throws {
        let repository = FriendshipParityRepository()
        let useCase = RemoveFriendUseCase(friendshipMutationRepository: repository)
        try await useCase.execute(userID: "viewer", friendID: "friend")
        XCTAssertEqual(repository.removals.map { [$0.0, $0.1] }, [["viewer", "friend"]])

        do {
            try await useCase.execute(userID: "viewer", friendID: "viewer")
            XCTFail("Expected cannotRemoveYourself")
        } catch is RemoveFriendError {
            XCTAssertEqual(repository.removals.count, 1)
        }
    }

    func testGetBlockedUsersLoadsProfilesAndSortsByUsername() async throws {
        let repository = FriendshipParityRepository()
        let profiles = FeedTestProfileRepository()
        repository.blockedIDs = ["z-user", "deleted-user", "a-user"]
        profiles.profiles["z-user"] = profile("zoe")
        profiles.profiles["a-user"] = profile("alice")

        let result = try await GetBlockedUsersUseCase(
            userBlockRepository: repository,
            userProfileRepository: profiles
        ).execute(for: "viewer")

        XCTAssertEqual(result.map { $0.username }, ["alice", "zoe"])
        XCTAssertEqual(profiles.requestedIDs, ["z-user", "deleted-user", "a-user"])
    }

    func testGetBlockedUsersSkipsDeletedAndMalformedProfilesButKeepsValidOnes() async throws {
        let repository = FriendshipParityRepository()
        repository.blockedIDs = ["deleted", "broken", "valid"]
        let profiles = FeedTestProfileRepository()
        profiles.handler = { id in
            if id == "broken" { throw UserProfileRepositoryError.invalidUserProfileData }
            if id == "valid" {
                return UserProfile(id: id, username: id, createdAt: Date(timeIntervalSince1970: 1))
            }
            return nil
        }

        let result = try await GetBlockedUsersUseCase(
            userBlockRepository: repository,
            userProfileRepository: profiles
        ).execute(for: "viewer")

        XCTAssertEqual(result.map { $0.id }, ["valid"])
        XCTAssertEqual(profiles.requestedIDs, ["deleted", "broken", "valid"])
    }

    func testGetBlockedUsersPropagatesBlockListErrors() async {
        let repository = FriendshipParityRepository()
        repository.blockedIDsError = TestFailure.expected
        let useCase = GetBlockedUsersUseCase(
            userBlockRepository: repository,
            userProfileRepository: FeedTestProfileRepository()
        )

        do {
            _ = try await useCase.execute(for: "viewer")
            XCTFail("Expected block-list failure")
        } catch TestFailure.expected {
            XCTAssertEqual(repository.blockedIDsCallCount, 1)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testObserveFriendshipsRejectsEmptyIDAndForwardsSnapshot() async throws {
        let repository = FriendshipParityRepository()
        repository.observedFriendships = [friendship(
            "accepted", members: ["viewer", "friend"], requester: "friend", status: .accepted, time: 1
        )]
        let useCase = ObserveFriendshipsUseCase(friendshipReadRepository: repository)

        do {
            _ = try useCase.execute(for: "")
            XCTFail("Expected missingUserID")
        } catch is ObserveFriendshipsError {}

        var received: [[Friendship]] = []
        for try await value in try useCase.execute(for: "viewer") { received.append(value) }
        XCTAssertEqual(received.count, 1)
        XCTAssertEqual(received.first, repository.observedFriendships)
        XCTAssertEqual(repository.observedUserIDs, ["viewer"])
    }

    func testObserveFriendshipsForwardsStreamFailure() async {
        let repository = FriendshipParityRepository()
        repository.observedError = TestFailure.expected
        let useCase = ObserveFriendshipsUseCase(friendshipReadRepository: repository)

        do {
            for try await _ in try useCase.execute(for: "viewer") {}
            XCTFail("Expected stream failure")
        } catch TestFailure.expected {
            XCTAssertEqual(repository.observedUserIDs, ["viewer"])
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private func makeIncomingUseCase(
        repository: FriendshipParityRepository,
        profiles: FeedTestProfileRepository
    ) -> LoadIncomingFriendRequestsUseCase {
        LoadIncomingFriendRequestsUseCase(
            friendshipReadRepository: repository,
            userBlockRepository: repository,
            userProfileRepository: profiles
        )
    }

    private func profile(_ username: String) -> UserProfile {
        UserProfile(id: username == "alice" ? "a-user" : username == "zoe" ? "z-user" : username,
                    username: username,
                    createdAt: Date(timeIntervalSince1970: 1))
    }

    private func friendship(
        _ id: String,
        members: [String],
        requester: String,
        status: FriendshipStatus,
        time: TimeInterval
    ) -> Friendship {
        Friendship(
            id: id,
            memberIDs: members,
            requestedBy: requester,
            status: status,
            createdAt: Date(timeIntervalSince1970: time),
            updatedAt: Date(timeIntervalSince1970: time)
        )
    }
}

@MainActor
private final class FriendshipParityRepository: FriendshipRepository {
    var incoming: [Friendship] = []
    var accepted: [Friendship] = []
    var observedFriendships: [Friendship] = []
    var blockedIDs: [String] = []
    var blockedPairs: Set<Set<String>> = []
    var incomingError: Error?
    var acceptedError: Error?
    var blockedIDsError: Error?
    var isBlockedError: Error?
    var sendError: Error?
    var observedError: Error?

    private(set) var incomingRequestCallCount = 0
    private(set) var acceptedFriendshipsCallCount = 0
    private(set) var blockedIDsCallCount = 0
    private(set) var sentRequests: [(String, String)] = []
    private(set) var responses: [(String, String, FriendRequestDecision)] = []
    private(set) var blocks: [(String, String)] = []
    private(set) var unblocks: [(String, String)] = []
    private(set) var removals: [(String, String)] = []
    private(set) var observedUserIDs: [String] = []

    func incomingRequests(for userID: String) async throws -> [Friendship] {
        incomingRequestCallCount += 1
        if let incomingError { throw incomingError }
        return incoming
    }

    func acceptedFriendships(for userID: String) async throws -> [Friendship] {
        acceptedFriendshipsCallCount += 1
        if let acceptedError { throw acceptedError }
        return accepted
    }

    func observeFriendships(for userID: String) -> AsyncThrowingStream<[Friendship], Error> {
        observedUserIDs.append(userID)
        let snapshot = observedFriendships
        let error = observedError
        return AsyncThrowingStream { continuation in
            if let error {
                continuation.finish(throwing: error)
            } else {
                continuation.yield(snapshot)
                continuation.finish()
            }
        }
    }

    func sendRequest(from requesterID: String, to recipientID: String) async throws {
        sentRequests.append((requesterID, recipientID))
        if let sendError { throw sendError }
    }

    func removeFriendship(between userID: String, and friendID: String) async throws {
        removals.append((userID, friendID))
    }

    func deleteFriendships(for userID: String) async throws {}

    func respond(to friendshipID: String, by userID: String, with decision: FriendRequestDecision) async throws {
        responses.append((friendshipID, userID, decision))
    }

    func deleteBlocks(for userID: String) async throws {}

    func blockUser(_ blockedUserID: String, by blockerID: String) async throws {
        blocks.append((blockerID, blockedUserID))
    }

    func blockedUserIDs(for userID: String) async throws -> [String] {
        blockedIDsCallCount += 1
        if let blockedIDsError { throw blockedIDsError }
        return blockedIDs
    }

    func unblockUser(_ blockedUserID: String, by blockerID: String) async throws {
        unblocks.append((blockerID, blockedUserID))
    }

    func isBlocked(between userID: String, and otherUserID: String) async throws -> Bool {
        if let isBlockedError { throw isBlockedError }
        return blockedPairs.contains([userID, otherUserID])
    }
}
