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

    func testEditingDoesNotPersistWhenVoteReadFailsOrDraftIsInvalid() async {
        let repository = LifecycleCapriceRepository()
        let votes = TestVoteRepository()
        votes.getVotesError = VotingTestError.expected
        let author = UpdateCapriceUseCase(
            repository: repository,
            voteRepository: votes,
            currentUserIDProvider: { "author" }
        )

        do {
            _ = try await edit(makeCaprice(), with: author)
            XCTFail("A vote read failure must abort editing.")
        } catch {
            XCTAssertTrue(error is VotingTestError)
        }

        votes.getVotesError = nil
        do {
            _ = try await author.execute(
                caprice: makeCaprice(),
                type: "Plan",
                question: "corta",
                answer1: "Sí",
                answer2: "No",
                price: nil
            )
            XCTFail("Invalid drafts must not be persisted.")
        } catch CapriceValidationError.questionTooShort {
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
        do {
            try await owner.execute(capriceID: "", ownerID: "author")
            XCTFail("An empty caprice ID must be rejected.")
        } catch DeleteCapriceUseCaseError.missingCapriceID {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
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
                capriceID: "",
                capriceOwnerUserID: "author",
                reporterUserID: "viewer",
                reason: .spam,
                details: ""
            )
            XCTFail("An empty caprice ID must be rejected.")
        } catch ReportCapriceUseCaseError.invalidData {
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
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

        repository.readError = VotingTestError.expected
        repository.cachedIDs = ["cached-report"]
        let reportedIDs = await useCase.loadReportedCapriceIDs(for: "viewer")
        XCTAssertEqual(reportedIDs, ["cached-report"])
        XCTAssertEqual(useCase.cachedReportedCapriceIDs(for: "viewer"), ["cached-report"])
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

    func testCommentsViewModelObservesSendsAndDeletesOnlyOwnComments() async {
        let repository = LifecycleCommentRepository()
        let profiles = TestUserProfileRepository()
        profiles.userIDSearchResult = UserProfile(
            id: "viewer",
            username: "testviewer",
            createdAt: Date()
        )
        let ownComment = CapriceComment(
            id: "own-comment",
            capriceID: "caprice-1",
            userID: "viewer",
            username: "testviewer",
            text: "Mi comentario",
            createdAt: Date()
        )
        let otherComment = CapriceComment(
            id: "other-comment",
            capriceID: "caprice-1",
            userID: "other",
            username: "otheruser",
            text: "Otro comentario",
            createdAt: Date()
        )
        repository.comments = [otherComment, ownComment]
        let viewModel = CapriceCommentsViewModel(
            capriceID: "caprice-1",
            observeComments: ObserveCapriceCommentsUseCase(repository: repository),
            postComment: PostCapriceCommentUseCase(
                repository: repository,
                getProfile: GetUserProfileUseCase(repository: profiles)
            ),
            deleteComment: DeleteCapriceCommentUseCase(repository: repository),
            currentUserID: { "viewer" }
        )

        XCTAssertTrue(viewModel.canDelete(ownComment))
        XCTAssertFalse(viewModel.canDelete(otherComment))
        await viewModel.observe(limit: 20)
        XCTAssertEqual(viewModel.comments.map(\.id), ["other-comment", "own-comment"])
        XCTAssertNil(viewModel.loadErrorMessage)

        let didSend = await viewModel.send("  Me gusta  ")
        XCTAssertTrue(didSend)
        XCTAssertEqual(repository.lastAdded?.text, "Me gusta")
        XCTAssertFalse(viewModel.isSending)

        await viewModel.delete(ownComment)
        XCTAssertEqual(repository.deleted.map(\.commentID), ["own-comment"])
        XCTAssertTrue(viewModel.deletingCommentIDs.isEmpty)
        XCTAssertNil(viewModel.deleteErrorMessage)
    }

    func testCommentsViewModelExposesSendDeleteAndObservationFailures() async {
        let repository = LifecycleCommentRepository()
        let profiles = TestUserProfileRepository()
        profiles.userIDSearchResult = UserProfile(id: "viewer", username: "viewer", createdAt: Date())
        let viewModel = CapriceCommentsViewModel(
            capriceID: "caprice-1",
            observeComments: ObserveCapriceCommentsUseCase(repository: repository),
            postComment: PostCapriceCommentUseCase(
                repository: repository,
                getProfile: GetUserProfileUseCase(repository: profiles)
            ),
            deleteComment: DeleteCapriceCommentUseCase(repository: repository),
            currentUserID: { "viewer" }
        )
        let comment = CapriceComment(
            id: "own-comment",
            capriceID: "caprice-1",
            userID: "viewer",
            username: "viewer",
            text: "Texto",
            createdAt: Date()
        )

        repository.observationError = VotingTestError.expected
        await viewModel.observe(limit: nil)
        XCTAssertNotNil(viewModel.loadErrorMessage)

        repository.observationError = nil
        repository.addError = VotingTestError.expected
        let didSend = await viewModel.send("Texto")
        XCTAssertFalse(didSend)
        XCTAssertNotNil(viewModel.sendErrorMessage)

        repository.deleteError = VotingTestError.expected
        await viewModel.delete(comment)
        XCTAssertNotNil(viewModel.deleteErrorMessage)
        XCTAssertTrue(viewModel.deletingCommentIDs.isEmpty)
    }

    func testOwnCapriceCommentNotificationsSkipOwnCommentsAndDeduplicate() async {
        let repository = LifecycleCommentRepository()
        let ownComment = CapriceComment(
            id: "own",
            capriceID: "caprice-1",
            userID: "owner",
            username: "owner",
            text: "Mi comentario",
            createdAt: Date()
        )
        let friendComment = CapriceComment(
            id: "friend",
            capriceID: "caprice-1",
            userID: "friend",
            username: "friend",
            text: "Buen capricho",
            createdAt: Date()
        )
        repository.newCommentSnapshots = [
            [ownComment, friendComment],
            [ownComment, friendComment]
        ]
        let notificationRepository = LifecycleCommentNotificationRepository()
        let viewModel = OwnCapriceCommentNotificationsViewModel(
            observeComments: ObserveCapriceCommentsUseCase(repository: repository),
            notifyComment: NotifyCapriceCommentUseCase(repository: notificationRepository),
            currentUserIDProvider: { "owner" }
        )

        await viewModel.observe(for: "owner")

        XCTAssertEqual(notificationRepository.notifiedCommentIDs, ["friend"])
        XCTAssertEqual(notificationRepository.recipients, ["owner"])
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

    var readError: Error?
    var cachedIDs: Set<String> = []

    func getReportedCapriceIDs(for reporterUserID: String) async throws -> Set<String> {
        if let readError { throw readError }
        return []
    }
    func cachedReportedCapriceIDs(for reporterUserID: String) -> Set<String> { cachedIDs }
}

@MainActor
private final class LifecycleCommentNotificationRepository: CapriceNotificationRepository {
    private(set) var notifiedCommentIDs: [String] = []
    private(set) var recipients: [String] = []

    func requestAuthorization() async throws -> Bool { true }
    func showCapriceCreated(for caprice: Caprice) async throws {}
    func showComment(_ comment: CapriceComment, recipientUserID: String) async throws {
        notifiedCommentIDs.append(comment.id)
        recipients.append(recipientUserID)
    }
    func schedulePollExpiration(for caprice: Caprice) async throws {}
    func cancelCapriceNotifications(capriceID: String) {}
}

@MainActor
private final class LifecycleCommentRepository: CapriceCommentRepository {
    private(set) var lastAdded: (username: String, text: String)?
    private(set) var addCount = 0
    private(set) var deleted: [(commentID: String, userID: String)] = []
    var comments: [CapriceComment] = []
    var newCommentSnapshots: [[CapriceComment]] = []
    var observationError: Error?
    var addError: Error?
    var deleteError: Error?

    func observe(capriceID: String, limit: Int?) -> AsyncThrowingStream<[CapriceComment], Error> {
        AsyncThrowingStream { continuation in
            if let observationError {
                continuation.finish(throwing: observationError)
            } else {
                continuation.yield(comments)
                continuation.finish()
            }
        }
    }

    func observeNewComments(
        for capriceOwnerUserID: String,
        since date: Date
    ) -> AsyncThrowingStream<[CapriceComment], Error> {
        AsyncThrowingStream { continuation in
            for snapshot in newCommentSnapshots {
                continuation.yield(snapshot)
            }
            continuation.finish()
        }
    }

    func add(capriceID: String, userID: String, username: String, text: String) async throws {
        if let addError { throw addError }
        addCount += 1
        lastAdded = (username, text)
    }

    func delete(capriceID: String, commentID: String, userID: String) async throws {
        if let deleteError { throw deleteError }
        deleted.append((commentID, userID))
    }
}
