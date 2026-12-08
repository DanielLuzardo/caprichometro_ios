import Foundation
import XCTest
@testable import Caprichometro

@MainActor
final class CapriceLifecycleAndCommentsTests: XCTestCase {
    func testEditingOpenCapricePreservesPublicationData() async throws {
        let repository = LifecycleCapriceRepository()
        let votes = TestVoteRepository()
        let original = makeCaprice()
        let useCase = UpdateCapriceUseCase(
            repository: repository,
            voteRepository: votes,
            currentUserIDProvider: { "author" }
        )

        let updated = try await useCase.execute(
            caprice: original,
            type: "Plan",
            question: " ¿Vamos al cine esta noche? ",
            answer1: " Sí, vamos ",
            answer2: " Mejor otro día ",
            price: 18
        )

        XCTAssertEqual(repository.updated.map(\.id), [original.id])
        XCTAssertEqual(updated.question, "¿Vamos al cine esta noche?")
        XCTAssertEqual(updated.type, "Plan")
        XCTAssertEqual(updated.price, 18)
        XCTAssertEqual(updated.timestamp, original.timestamp)
        XCTAssertEqual(updated.imageURL, original.imageURL)
        XCTAssertEqual(updated.visibleToUserIDs, original.visibleToUserIDs)
        XCTAssertEqual(updated.nearbyCell, original.nearbyCell)
        XCTAssertEqual(updated.locationCell, original.locationCell)
    }

    func testEditingRejectsOtherAuthorClosedPollAndExistingVote() async {
        let repository = LifecycleCapriceRepository()
        let votes = TestVoteRepository()
        let open = makeCaprice()
        let otherAuthor = UpdateCapriceUseCase(
            repository: repository,
            voteRepository: votes,
            currentUserIDProvider: { "someone-else" }
        )
        do {
            _ = try await edit(open, with: otherAuthor)
            XCTFail("Another user must not edit the caprice.")
        } catch UpdateCapriceUseCaseError.notAuthor {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let author = UpdateCapriceUseCase(
            repository: repository,
            voteRepository: votes,
            currentUserIDProvider: { "author" }
        )
        do {
            _ = try await edit(makeCaprice(ageMilliseconds: 301_000), with: author)
            XCTFail("An expired poll must not be edited.")
        } catch UpdateCapriceUseCaseError.pollClosed {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        votes.votes = [VotingFixture.vote(capriceID: open.id)]
        do {
            _ = try await edit(open, with: author)
            XCTFail("A poll with votes must not be edited.")
        } catch UpdateCapriceUseCaseError.hasVotes {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(repository.updated.isEmpty)
    }

    func testOwnerCanDeleteOpenOrClosedCapriceButOthersCannot() async throws {
        let repository = LifecycleCapriceRepository()
        let owner = DeleteCapriceUseCase(
            repository: repository,
            currentUserIDProvider: { "author" }
        )
        try await owner.execute(capriceID: "open", ownerID: "author")
        try await owner.execute(capriceID: "closed", ownerID: "author")
        XCTAssertEqual(repository.deleted.map(\.id), ["open", "closed"])

        let otherUser = DeleteCapriceUseCase(
            repository: repository,
            currentUserIDProvider: { "someone-else" }
        )
        do {
            try await otherUser.execute(capriceID: "open", ownerID: "author")
            XCTFail("Another user must not delete the caprice.")
        } catch DeleteCapriceUseCaseError.notAuthor {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertEqual(repository.deleted.count, 2)
    }

    func testReportRejectsOwnPostAndTrimsStoredDetails() async throws {
        let repository = LifecycleReportRepository()
        let useCase = ReportCapriceUseCase(repository: repository)
        do {
            try await useCase.execute(
                capriceID: "caprice-1",
                capriceOwnerUserID: "author",
                reporterUserID: "author",
                reason: .spam,
                details: "same user"
            )
            XCTFail("Authors must not report their own caprice.")
        } catch ReportCapriceUseCaseError.cannotReportOwnCaprice {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertNil(repository.lastReport)

        try await useCase.execute(
            capriceID: "caprice-1",
            capriceOwnerUserID: "author",
            reporterUserID: "viewer",
            reason: .offensive,
            details: "  " + String(repeating: "x", count: 210) + "  "
        )
        XCTAssertEqual(repository.lastReport?.capriceID, "caprice-1")
        XCTAssertEqual(repository.lastReport?.reporterID, "viewer")
        XCTAssertEqual(repository.lastReport?.reason, .offensive)
        XCTAssertEqual(repository.lastReport?.details.count, 200)
    }

    func testCommentsValidateTextAndOnlyTheirAuthorCanDelete() async throws {
        let repository = LifecycleCommentRepository()
        let profiles = TestUserProfileRepository()
        profiles.userIDSearchResult = UserProfile(
            id: "viewer",
            username: "testviewer",
            createdAt: Date()
        )
        let post = PostCapriceCommentUseCase(
            repository: repository,
            getProfile: GetUserProfileUseCase(repository: profiles)
        )

        try await post.execute(capriceID: "caprice-1", userID: "viewer", text: "  Buen capricho  ")
        XCTAssertEqual(repository.lastAdded?.username, "testviewer")
        XCTAssertEqual(repository.lastAdded?.text, "Buen capricho")

        for invalidText in ["   ", String(repeating: "a", count: 201)] {
            do {
                try await post.execute(capriceID: "caprice-1", userID: "viewer", text: invalidText)
                XCTFail("Invalid comment text must not be stored.")
            } catch is PostCapriceCommentError {
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
        }
        XCTAssertEqual(repository.addCount, 1)

        let comment = CapriceComment(
            id: "comment-1",
            capriceID: "caprice-1",
            userID: "viewer",
            username: "testviewer",
            text: "Buen capricho",
            createdAt: Date()
        )
        let delete = DeleteCapriceCommentUseCase(repository: repository)
        do {
            try await delete.execute(comment, userID: "someone-else")
            XCTFail("Another user must not delete the comment.")
        } catch DeleteCapriceCommentError.notAuthor {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(repository.deleted.isEmpty)

        try await delete.execute(comment, userID: "viewer")
        XCTAssertEqual(repository.deleted.map(\.commentID), ["comment-1"])
    }

    private func makeCaprice(ageMilliseconds: Int64 = 10_000) -> Caprice {
        Caprice(
            id: "caprice-1",
            userID: "author",
            type: "Compra",
            question: "¿Me compro esto?",
            answer1: "Sí, cómpralo",
            answer2: "No, mejor espera",
            timestamp: Int64(Date().timeIntervalSince1970 * 1_000) - ageMilliseconds,
            imageURL: "https://example.test/photo.webp",
            visibleToUserIDs: ["author", "viewer"],
            nearbyCell: "v1_2608_3525",
            locationCell: "v1_2608_3525"
        )
    }

    private func edit(
        _ caprice: Caprice,
        with useCase: UpdateCapriceUseCase
    ) async throws -> Caprice {
        try await useCase.execute(
            caprice: caprice,
            type: "Plan",
            question: "¿Vamos al cine?",
            answer1: "Sí, vamos",
            answer2: "No, otro día",
            price: nil
        )
    }
}

@MainActor
private final class LifecycleCapriceRepository: CapriceRepository {
    private(set) var updated: [Caprice] = []
    private(set) var deleted: [(id: String, ownerID: String)] = []

    func save(_ caprice: Caprice) async throws -> String { caprice.id }
    func updateCaprice(_ caprice: Caprice) async throws { updated.append(caprice) }
    func deleteCaprice(id: String, ownerID: String) async throws {
        deleted.append((id, ownerID))
    }
    func deleteCaprices(for userID: String) async throws {}
    func getCaprices(userID: String, limit: Int) async throws -> [Caprice] { [] }
}

@MainActor
private final class LifecycleReportRepository: CapriceReportRepository {
    private(set) var lastReport: (
        capriceID: String,
        reporterID: String,
        reason: CapriceReportReason,
        details: String
    )?

    func reportCaprice(
        capriceID: String,
        capriceOwnerUserID: String,
        reporterUserID: String,
        reason: CapriceReportReason,
        details: String
    ) async throws {
        lastReport = (capriceID, reporterUserID, reason, details)
    }

    func getReportedCapriceIDs(for reporterUserID: String) async throws -> Set<String> { [] }
    func cachedReportedCapriceIDs(for reporterUserID: String) -> Set<String> { [] }
}

@MainActor
private final class LifecycleCommentRepository: CapriceCommentRepository {
    private(set) var lastAdded: (username: String, text: String)?
    private(set) var addCount = 0
    private(set) var deleted: [(commentID: String, userID: String)] = []

    func observe(capriceID: String, limit: Int?) -> AsyncThrowingStream<[CapriceComment], Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func observeNewComments(
        for capriceOwnerUserID: String,
        since date: Date
    ) -> AsyncThrowingStream<[CapriceComment], Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func add(capriceID: String, userID: String, username: String, text: String) async throws {
        addCount += 1
        lastAdded = (username, text)
    }

    func delete(capriceID: String, commentID: String, userID: String) async throws {
        deleted.append((commentID, userID))
    }
}
