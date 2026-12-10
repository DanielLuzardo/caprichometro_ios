import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class NotifyCommentUseCaseParityTests: XCTestCase {
    func testCommentNotificationIsSkippedForTheCommentAuthor() async throws {
        let repository = CommentNotificationStub()
        let useCase = NotifyCapriceCommentUseCase(repository: repository)

        try await useCase.execute(comment(userID: "owner"), recipientUserID: "owner")

        XCTAssertEqual(repository.authorizationRequestCount, 0)
        XCTAssertTrue(repository.shownComments.isEmpty)
    }

    func testCommentNotificationRequiresAuthorization() async throws {
        let repository = CommentNotificationStub()
        repository.isAuthorized = false

        try await NotifyCapriceCommentUseCase(repository: repository)
            .execute(comment(userID: "friend"), recipientUserID: "owner")

        XCTAssertEqual(repository.authorizationRequestCount, 1)
        XCTAssertTrue(repository.shownComments.isEmpty)
    }

    func testAuthorizedCommentNotificationTargetsTheCapriceOwner() async throws {
        let repository = CommentNotificationStub()
        let comment = comment(userID: "friend")

        try await NotifyCapriceCommentUseCase(repository: repository)
            .execute(comment, recipientUserID: "owner")

        XCTAssertEqual(repository.shownComments.count, 1)
        XCTAssertEqual(repository.shownComments.first?.commentID, comment.id)
        XCTAssertEqual(repository.shownComments.first?.recipientID, "owner")
    }

    func testCommentNotificationAuthorizationFailurePropagates() async {
        let repository = CommentNotificationStub()
        repository.authorizationError = TestFailure.expected

        do {
            try await NotifyCapriceCommentUseCase(repository: repository)
                .execute(comment(userID: "friend"), recipientUserID: "owner")
            XCTFail("Expected authorization error")
        } catch TestFailure.expected {
            XCTAssertTrue(repository.shownComments.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private func comment(userID: String) -> CapriceComment {
        CapriceComment(
            id: "comment-1", capriceID: "caprice-1", userID: userID,
            username: "tester", text: "Me gusta", createdAt: Date(timeIntervalSince1970: 1)
        )
    }
}

@MainActor
private final class CommentNotificationStub: CapriceNotificationRepository {
    var isAuthorized = true
    var authorizationError: Error?
    private(set) var authorizationRequestCount = 0
    private(set) var shownComments: [(commentID: String, recipientID: String)] = []

    func requestAuthorization() async throws -> Bool {
        authorizationRequestCount += 1
        if let authorizationError { throw authorizationError }
        return isAuthorized
    }

    func showCapriceCreated(for caprice: Caprice) async throws {}

    func showComment(_ comment: CapriceComment, recipientUserID: String) async throws {
        shownComments.append((comment.id, recipientUserID))
    }

    func schedulePollExpiration(for caprice: Caprice) async throws {}
    func cancelCapriceNotifications(capriceID: String) {}
}
