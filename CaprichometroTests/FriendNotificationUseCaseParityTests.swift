import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class FriendNotificationUseCaseParityTests: XCTestCase {
    func testActiveVisibleCapriceNotifiesFriendAndRecordsCheckpoint() async throws {
        let repository = FriendNotificationStub()
        let history = NotificationHistoryStub()
        let caprice = makeCaprice()
        let useCase = makeUseCase(repository: repository, history: history, now: caprice.timestamp + 60_000)

        let notified = try await useCase.execute(
            for: caprice, authorUsername: "author", recipientUserID: "friend"
        )

        XCTAssertTrue(notified)
        XCTAssertEqual(repository.friendCaprices.count, 1)
        XCTAssertEqual(repository.friendCaprices.first?.author, "author")
        XCTAssertEqual(history.capriceCheckpoints.count, 1)
    }

    func testFriendNotificationRejectsOwnOrOutOfAudienceCaprice() async throws {
        let repository = FriendNotificationStub()
        let history = NotificationHistoryStub()
        let useCase = makeUseCase(repository: repository, history: history, now: 1_100_000)

        let own = try await useCase.execute(
            for: makeCaprice(userID: "friend"), authorUsername: "friend", recipientUserID: "friend"
        )
        let hidden = try await useCase.execute(
            for: makeCaprice(visibleTo: ["someone-else"]),
            authorUsername: "author", recipientUserID: "friend"
        )

        XCTAssertFalse(own)
        XCTAssertFalse(hidden)
        XCTAssertEqual(repository.authorizationRequestCount, 0)
    }

    func testFriendNotificationDoesNotNotifyAfterPollExpiry() async throws {
        let repository = FriendNotificationStub()
        let history = NotificationHistoryStub()
        let caprice = makeCaprice()
        let useCase = makeUseCase(
            repository: repository,
            history: history,
            now: caprice.expirationTimestamp
        )

        let notified = try await useCase.execute(
            for: caprice, authorUsername: "author", recipientUserID: "friend"
        )

        XCTAssertFalse(notified)
        XCTAssertEqual(repository.authorizationRequestCount, 0)
    }

    func testFriendNotificationHonorsDeniedAuthorization() async throws {
        let repository = FriendNotificationStub()
        repository.isAuthorized = false
        let history = NotificationHistoryStub()
        let caprice = makeCaprice()
        let useCase = makeUseCase(repository: repository, history: history, now: caprice.timestamp + 1)

        let notified = try await useCase.execute(
            for: caprice, authorUsername: "author", recipientUserID: "friend"
        )

        XCTAssertFalse(notified)
        XCTAssertTrue(repository.friendCaprices.isEmpty)
        XCTAssertTrue(history.capriceCheckpoints.isEmpty)
    }

    func testFriendNotificationSuppressesAlreadyDeliveredCaprice() async throws {
        let repository = FriendNotificationStub()
        let history = NotificationHistoryStub()
        let caprice = makeCaprice()
        history.markNotified(caprice, for: "friend")
        let useCase = makeUseCase(repository: repository, history: history, now: caprice.timestamp + 1)

        let notified = try await useCase.execute(
            for: caprice, authorUsername: "author", recipientUserID: "friend"
        )

        XCTAssertFalse(notified)
        XCTAssertEqual(repository.authorizationRequestCount, 0)
    }

    func testFriendNotificationRechecksExpiryAfterAuthorizationReturns() async throws {
        let repository = FriendNotificationStub()
        let history = NotificationHistoryStub()
        let caprice = makeCaprice()
        var now = caprice.timestamp + 1
        repository.onRequestAuthorization = { now = caprice.expirationTimestamp }
        let useCase = makeUseCase(repository: repository, history: history, now: { now })

        let notified = try await useCase.execute(
            for: caprice, authorUsername: "author", recipientUserID: "friend"
        )

        XCTAssertFalse(notified)
        XCTAssertTrue(repository.friendCaprices.isEmpty)
        XCTAssertTrue(history.capriceCheckpoints.isEmpty)
    }

    func testFinalDecisionNotificationIsDeliveredOnceAndRecorded() async throws {
        let repository = FriendNotificationStub()
        let history = NotificationHistoryStub()
        let caprice = makeCaprice(finalDecision: 2, decidedAt: 1_350_000)
        let useCase = makeUseCase(repository: repository, history: history, now: 1_400_000)

        let first = try await useCase.executeFinalDecision(
            for: caprice, authorUsername: "author", recipientUserID: "friend"
        )
        let second = try await useCase.executeFinalDecision(
            for: caprice, authorUsername: "author", recipientUserID: "friend"
        )

        XCTAssertTrue(first)
        XCTAssertFalse(second)
        XCTAssertEqual(repository.finalDecisions.count, 1)
        XCTAssertTrue(history.hasNotifiedFinalDecision(caprice, for: "friend"))
    }

    func testFinalDecisionNotificationRejectsInvalidDecisionTimeAndAudience() async throws {
        let repository = FriendNotificationStub()
        let history = NotificationHistoryStub()
        let useCase = makeUseCase(repository: repository, history: history, now: 1_400_000)
        let invalidDecision = makeCaprice(finalDecision: 3, decidedAt: 1_350_000)
        let decidedTooEarly = makeCaprice(finalDecision: 1, decidedAt: 1_299_999)
        let hidden = makeCaprice(finalDecision: 1, decidedAt: 1_350_000, visibleTo: ["other"])

        for caprice in [invalidDecision, decidedTooEarly, hidden] {
            let notified = try await useCase.executeFinalDecision(
                for: caprice, authorUsername: "author", recipientUserID: "friend"
            )
            XCTAssertFalse(notified)
        }
        XCTAssertEqual(repository.authorizationRequestCount, 0)
    }

    func testFinalDecisionNotificationHonorsDeniedAuthorization() async throws {
        let repository = FriendNotificationStub()
        repository.isAuthorized = false
        let history = NotificationHistoryStub()
        let caprice = makeCaprice(finalDecision: 1, decidedAt: 1_350_000)
        let useCase = makeUseCase(repository: repository, history: history, now: 1_400_000)

        let notified = try await useCase.executeFinalDecision(
            for: caprice, authorUsername: "author", recipientUserID: "friend"
        )

        XCTAssertFalse(notified)
        XCTAssertTrue(repository.finalDecisions.isEmpty)
        XCTAssertFalse(history.hasNotifiedFinalDecision(caprice, for: "friend"))
    }

    private func makeUseCase(
        repository: FriendNotificationStub,
        history: NotificationHistoryStub,
        now: @escaping @MainActor () -> Int64
    ) -> NotifyFriendCapriceUseCase {
        NotifyFriendCapriceUseCase(
            repository: repository,
            historyRepository: history,
            currentTimestampProvider: now
        )
    }

    private func makeUseCase(
        repository: FriendNotificationStub,
        history: NotificationHistoryStub,
        now: Int64
    ) -> NotifyFriendCapriceUseCase {
        makeUseCase(repository: repository, history: history, now: { now })
    }

    private func makeCaprice(
        userID: String = "author",
        finalDecision: Int? = nil,
        decidedAt: Int64? = nil,
        visibleTo: [String] = ["friend"]
    ) -> Caprice {
        Caprice(
            id: "caprice-1", userID: userID, type: "Compra", question: "Question",
            answer1: "Yes", answer2: "No", timestamp: 1_000_000,
            visibleToUserIDs: visibleTo, finalDecision: finalDecision, finalDecisionAt: decidedAt
        )
    }
}

@MainActor
private final class FriendNotificationStub: FriendCapriceNotificationRepository {
    var isAuthorized = true
    var onRequestAuthorization: (@MainActor () -> Void)?
    private(set) var authorizationRequestCount = 0
    private(set) var friendCaprices: [(author: String, recipient: String)] = []
    private(set) var finalDecisions: [(author: String, recipient: String)] = []

    func requestAuthorization() async throws -> Bool {
        authorizationRequestCount += 1
        onRequestAuthorization?()
        return isAuthorized
    }

    func showFriendCaprice(for caprice: Caprice, authorUsername: String, recipientUserID: String) async throws {
        friendCaprices.append((authorUsername, recipientUserID))
    }

    func showFinalDecision(for caprice: Caprice, authorUsername: String, recipientUserID: String) async throws {
        finalDecisions.append((authorUsername, recipientUserID))
    }
}

@MainActor
private final class NotificationHistoryStub: CapriceNotificationHistoryRepository {
    private(set) var capriceCheckpoints: [String: CapriceNotificationCheckpoint] = [:]
    private var finalDecisionKeys: Set<String> = []

    func lastNotifiedCaprice(for userID: String, from friendID: String) -> CapriceNotificationCheckpoint? {
        capriceCheckpoints["\(userID)|\(friendID)"]
    }

    func markNotified(_ caprice: Caprice, for userID: String) {
        capriceCheckpoints["\(userID)|\(caprice.userID)"] = CapriceNotificationCheckpoint(
            capriceID: caprice.id, timestamp: caprice.timestamp
        )
    }

    func hasNotifiedFinalDecision(_ caprice: Caprice, for userID: String) -> Bool {
        finalDecisionKeys.contains("\(userID)|\(caprice.id)")
    }

    func markFinalDecisionNotified(_ caprice: Caprice, for userID: String) {
        finalDecisionKeys.insert("\(userID)|\(caprice.id)")
    }
}
