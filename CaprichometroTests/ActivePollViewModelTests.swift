import Foundation
import Observation
import XCTest
@testable import Caprichometro

@MainActor
final class ActivePollViewModelTests: XCTestCase {
    func testFriendWaitsForPersonalVoteBeforeEnablingVoting() async {
        let viewModel = makeViewModel(repository: TestVoteRepository())
        let date = VotingFixture.date()
        XCTAssertNil(viewModel.pollState(at: date))
        XCTAssertFalse(viewModel.canVote(at: date))

        await viewModel.loadVote()

        XCTAssertEqual(viewModel.pollState(at: date), .active(remainingMillis: 300_000))
        XCTAssertTrue(viewModel.canVote(at: date))
        XCTAssertFalse(viewModel.canShowPercentages(at: date))
    }

    func testAuthorCannotVoteAndDoesNotQueryPersonalVote() async {
        let repository = TestVoteRepository()
        let viewModel = makeViewModel(repository: repository, currentUserIDProvider: { VotingFixture.authorID })
        await viewModel.loadVote()
        await viewModel.castVote(option: 1, at: VotingFixture.date())

        XCTAssertEqual(viewModel.pollState(at: VotingFixture.date()), .author(remainingMillis: 300_000, summary: nil))
        XCTAssertFalse(viewModel.canVote(at: VotingFixture.date()))
        XCTAssertEqual(repository.getUserVoteCallCount, 0)
        XCTAssertEqual(repository.castVoteCallCount, 0)
    }

    func testSavedVoteIsRestoredAndCannotBeChanged() async {
        let repository = TestVoteRepository()
        let savedVote = VotingFixture.vote(option: 2)
        repository.votes = [savedVote]
        let viewModel = makeViewModel(repository: repository)
        await viewModel.loadVote()
        await viewModel.castVote(option: 1, at: VotingFixture.date())

        XCTAssertEqual(viewModel.userVote, savedVote)
        XCTAssertEqual(viewModel.pollState(at: VotingFixture.date()), .voted(selectedOption: 2, remainingMillis: 300_000, summary: nil))
        XCTAssertTrue(viewModel.canShowPercentages(at: VotingFixture.date()))
        XCTAssertEqual(repository.castVoteCallCount, 0)
    }

    func testExpiryTakesPriorityOverAuthorAndPreviouslyVotedStates() async {
        for userID in [VotingFixture.friendID, VotingFixture.authorID] {
            let repository = TestVoteRepository()
            repository.votes = [VotingFixture.vote()]
            let viewModel = makeViewModel(repository: repository, currentUserIDProvider: { userID })
            await viewModel.loadVote()
            let deadline = VotingFixture.date(offsetMillis: 300_000)

            XCTAssertEqual(viewModel.pollState(at: deadline), .expired(verdict: nil))
            XCTAssertFalse(viewModel.canVote(at: deadline))
            XCTAssertNil(viewModel.pollState(at: deadline)?.verdict)
        }
    }

    func testSuccessfulVoteSelectsOptionAndDisablesFurtherVoting() async {
        let repository = TestVoteRepository()
        let viewModel = makeViewModel(repository: repository)
        await viewModel.loadVote()
        await viewModel.castVote(option: 2, at: VotingFixture.date())

        XCTAssertEqual(viewModel.userVote?.option, 2)
        XCTAssertEqual(viewModel.pollState(at: VotingFixture.date())?.selectedOption, 2)
        XCTAssertFalse(viewModel.canVote(at: VotingFixture.date()))
        XCTAssertFalse(viewModel.isCastingVote)
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertEqual(repository.votes.count, 1)
    }

    func testFailedVoteRemainsUnselectedAndCanBeRetried() async {
        let repository = TestVoteRepository()
        repository.castVoteError = VotingTestError.expected
        let viewModel = makeViewModel(repository: repository)
        await viewModel.loadVote()
        await viewModel.castVote(option: 1, at: VotingFixture.date())
        XCTAssertNil(viewModel.userVote)
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertTrue(viewModel.canVote(at: VotingFixture.date()))

        repository.castVoteError = nil
        await viewModel.castVote(option: 1, at: VotingFixture.date())

        XCTAssertEqual(repository.castVoteCallCount, 2)
        XCTAssertEqual(viewModel.userVote?.option, 1)
        XCTAssertNil(viewModel.errorMessage)
    }

    func testPersonalVoteReadFailureDoesNotEnableVoting() async {
        let repository = TestVoteRepository()
        repository.getUserVoteError = VotingTestError.expected
        let viewModel = makeViewModel(repository: repository)
        await viewModel.loadVote()

        XCTAssertFalse(viewModel.hasLoadedVote)
        XCTAssertFalse(viewModel.canVote(at: VotingFixture.date()))
        XCTAssertNil(viewModel.pollState(at: VotingFixture.date()))
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testSecondTapWhileSavingDoesNotSendAnotherVote() async {
        let repository = TestVoteRepository()
        let started = expectation(description: "First vote reached repository")
        var pendingVote: CheckedContinuation<Vote, Error>?
        repository.castVoteHandler = { _ in
            try await withCheckedThrowingContinuation { continuation in
                pendingVote = continuation
                started.fulfill()
            }
        }
        let viewModel = makeViewModel(repository: repository)
        await viewModel.loadVote()
        let task = Task { await viewModel.castVote(option: 1, at: VotingFixture.date()) }
        await fulfillment(of: [started], timeout: 2)

        XCTAssertTrue(viewModel.isCastingVote)
        XCTAssertFalse(viewModel.canVote(at: VotingFixture.date()))
        await viewModel.castVote(option: 2, at: VotingFixture.date())
        XCTAssertEqual(repository.castVoteCallCount, 1)

        pendingVote?.resume(returning: VotingFixture.vote())
        await task.value
        XCTAssertEqual(viewModel.userVote?.option, 1)
        XCTAssertFalse(viewModel.isCastingVote)
    }

    func testLiveSnapshotsRestoreOwnVoteAndUpdatePercentages() async {
        let repository = TestVoteRepository()
        let viewModel = makeViewModel(repository: repository)
        let task = await startObservation(viewModel, repository: repository)
        defer { task.cancel() }
        let firstSnapshot = expectation(description: "First confirmed snapshot")
        withObservationTracking {
            _ = viewModel.hasLoadedVotes
        } onChange: { firstSnapshot.fulfill() }
        repository.emit([])
        await fulfillment(of: [firstSnapshot], timeout: 2)
        XCTAssertEqual(viewModel.voteSummary.totalCount, 0)
        XCTAssertFalse(viewModel.canShowPercentages(at: VotingFixture.date()))

        let nextSnapshot = expectation(description: "Remote votes updated")
        withObservationTracking {
            _ = viewModel.votes
        } onChange: { nextSnapshot.fulfill() }
        repository.emit([
            VotingFixture.vote(), VotingFixture.vote(option: 2, voterID: "friend-2"),
            VotingFixture.vote(option: 3, voterID: "invalid"),
            VotingFixture.vote(voterID: "other", capriceID: "other-caprice")
        ])
        await fulfillment(of: [nextSnapshot], timeout: 2)

        XCTAssertEqual(viewModel.userVote?.option, 1)
        XCTAssertTrue(viewModel.canShowPercentages(at: VotingFixture.date()))
        XCTAssertFalse(viewModel.canVote(at: VotingFixture.date()))
        XCTAssertEqual(viewModel.voteSummary.totalCount, 2)
        XCTAssertEqual(viewModel.voteSummary.percentage(for: 1), 50)
        XCTAssertEqual(viewModel.voteSummary.percentage(for: 2), 50)
        task.cancel()
        await task.value
    }

    func testInitialObservationErrorDoesNotInventAnEmptyVerdict() async {
        let repository = TestVoteRepository()
        let viewModel = makeViewModel(repository: repository)
        let task = await startObservation(viewModel, repository: repository)
        defer { task.cancel() }
        repository.finish(throwing: VotingTestError.expected)
        await task.value

        XCTAssertFalse(viewModel.hasLoadedVotes)
        XCTAssertNil(viewModel.verdict)
        XCTAssertEqual(viewModel.pollState(at: VotingFixture.date(offsetMillis: 300_000)), .expired(verdict: nil))
        XCTAssertNotNil(viewModel.votesErrorMessage)
        XCTAssertFalse(viewModel.isLoadingVotes)
    }

    func testObservationErrorPreservesLastConfirmedResult() async {
        let repository = TestVoteRepository()
        let viewModel = makeViewModel(repository: repository)
        let task = await startObservation(viewModel, repository: repository)
        defer { task.cancel() }
        let loaded = expectation(description: "Confirmed votes loaded")
        withObservationTracking {
            _ = viewModel.hasLoadedVotes
        } onChange: { loaded.fulfill() }
        repository.emit([VotingFixture.vote(option: 2)])
        await fulfillment(of: [loaded], timeout: 2)

        repository.finish(throwing: VotingTestError.expected)
        await task.value

        XCTAssertEqual(viewModel.verdict?.outcome, .winner(option: 2))
        XCTAssertEqual(viewModel.voteSummary.totalCount, 1)
        XCTAssertNotNil(viewModel.votesErrorMessage)
    }

    func testCancellingObservationTerminatesStreamWithoutShowingError() async {
        let repository = TestVoteRepository()
        let terminated = expectation(description: "Listener terminated")
        repository.onObservationTerminated = { terminated.fulfill() }
        let viewModel = makeViewModel(repository: repository)
        let task = await startObservation(viewModel, repository: repository)
        task.cancel()
        await task.value
        await fulfillment(of: [terminated], timeout: 2)

        XCTAssertFalse(viewModel.isObservingVotes)
        XCTAssertFalse(viewModel.isLoadingVotes)
        XCTAssertNil(viewModel.votesErrorMessage)
    }

    func testAccountChangeDiscardsPreviousAccountsResults() async {
        let repository = TestVoteRepository()
        let session = TestVotingSession(userID: VotingFixture.friendID)
        let viewModel = makeViewModel(repository: repository, currentUserIDProvider: { session.userID })
        let task = await startObservation(viewModel, repository: repository)
        defer { task.cancel() }
        let loaded = expectation(description: "First account votes loaded")
        withObservationTracking {
            _ = viewModel.hasLoadedVotes
        } onChange: { loaded.fulfill() }
        repository.emit([VotingFixture.vote()])
        await fulfillment(of: [loaded], timeout: 2)

        session.userID = "another-account"
        XCTAssertNil(viewModel.pollState(at: VotingFixture.date()))
        XCTAssertFalse(viewModel.canShowPercentages(at: VotingFixture.date()))
        repository.emit([VotingFixture.vote()])
        await task.value

        XCTAssertTrue(viewModel.votes.isEmpty)
        XCTAssertFalse(viewModel.hasLoadedVotes)
        XCTAssertNil(viewModel.verdict)
        XCTAssertFalse(viewModel.isObservingVotes)
    }

    func testMissingSessionDoesNotReadOrObserveVotes() async {
        let repository = TestVoteRepository()
        let viewModel = makeViewModel(repository: repository, currentUserIDProvider: { nil })
        await viewModel.loadVote()
        await viewModel.observeVotes()
        await viewModel.castVote(option: 1, at: VotingFixture.date())

        XCTAssertNil(viewModel.pollState(at: VotingFixture.date()))
        XCTAssertEqual(repository.getUserVoteCallCount, 0)
        XCTAssertEqual(repository.castVoteCallCount, 0)
        XCTAssertTrue(repository.observedCapriceIDs.isEmpty)
    }

    func testFirstSnapshotInvalidatesAnAlreadyClosedPollWithoutLoadingPersonalVote() async {
        let repository = TestVoteRepository()
        let viewModel = makeViewModel(repository: repository)
        let closedDate = VotingFixture.date(offsetMillis: 400_000)
        let invalidated = expectation(description: "Closed result became observable")
        // Reproduce la primera lectura de ResultView, sin llamar a loadVote().
        let initialVerdict = withObservationTracking {
            viewModel.pollState(at: closedDate)?.verdict
        } onChange: { invalidated.fulfill() }
        XCTAssertNil(initialVerdict)
        let task = await startObservation(viewModel, repository: repository)
        defer { task.cancel() }

        repository.emit([VotingFixture.vote(option: 2)])
        await fulfillment(of: [invalidated], timeout: 2)

        XCTAssertEqual(viewModel.pollState(at: closedDate)?.verdict?.outcome, .winner(option: 2))
        XCTAssertEqual(repository.getUserVoteCallCount, 0)
        task.cancel()
        await task.value
    }

    func testActivePollUpdatesAndDeletesUsingConfiguredLifecycleUseCases() async {
        let voteRepository = TestVoteRepository()
        let capriceRepository = ActivePollLifecycleRepository()
        let timestamp = Int64(Date().timeIntervalSince1970 * 1_000)
        let caprice = Caprice(
            id: "editable-caprice",
            userID: "author",
            type: "Compra",
            question: "¿Me lo compro?",
            answer1: "Sí",
            answer2: "No",
            timestamp: timestamp
        )
        let viewModel = ActivePollViewModel(
            caprice: caprice,
            repository: voteRepository,
            castVoteUseCase: CastVoteUseCase(repository: voteRepository),
            observeVotesUseCase: ObserveVotesUseCase(repository: voteRepository),
            updateCapriceUseCase: UpdateCapriceUseCase(
                repository: capriceRepository,
                voteRepository: voteRepository,
                currentUserIDProvider: { "author" }
            ),
            deleteCapriceUseCase: DeleteCapriceUseCase(
                repository: capriceRepository,
                currentUserIDProvider: { "author" }
            ),
            currentUserIDProvider: { "author" }
        )

        let updated = await viewModel.updateCaprice(
            type: "Plan",
            question: "¿Voy a correr?",
            answer1: "Sí",
            answer2: "No",
            price: nil
        )
        XCTAssertEqual(updated?.question, "¿Voy a correr?")
        XCTAssertEqual(viewModel.caprice.question, "¿Voy a correr?")
        XCTAssertEqual(capriceRepository.updated.map(\.id), ["editable-caprice"])
        XCTAssertNil(viewModel.capriceMutationErrorMessage)
        XCTAssertFalse(viewModel.isUpdatingCaprice)

        let deleted = await viewModel.deleteCaprice()
        XCTAssertTrue(deleted)
        XCTAssertEqual(capriceRepository.deleted.map(\.id), ["editable-caprice"])
        XCTAssertFalse(viewModel.isDeletingCaprice)
    }

    func testActivePollLifecycleReportsFailuresAndHandlesMissingOptionalUseCases() async {
        let voteRepository = TestVoteRepository()
        let capriceRepository = ActivePollLifecycleRepository()
        let timestamp = Int64(Date().timeIntervalSince1970 * 1_000)
        let caprice = Caprice(
            id: "editable-caprice",
            userID: "author",
            type: "Compra",
            question: "¿Me lo compro?",
            answer1: "Sí",
            answer2: "No",
            timestamp: timestamp
        )
        let viewModel = ActivePollViewModel(
            caprice: caprice,
            repository: voteRepository,
            castVoteUseCase: CastVoteUseCase(repository: voteRepository),
            observeVotesUseCase: ObserveVotesUseCase(repository: voteRepository),
            updateCapriceUseCase: UpdateCapriceUseCase(
                repository: capriceRepository,
                voteRepository: voteRepository,
                currentUserIDProvider: { "author" }
            ),
            deleteCapriceUseCase: DeleteCapriceUseCase(
                repository: capriceRepository,
                currentUserIDProvider: { "author" }
            ),
            currentUserIDProvider: { "author" }
        )

        capriceRepository.updateError = VotingTestError.expected
        let updateResult = await viewModel.updateCaprice(
            type: "Plan",
            question: "¿Voy a correr?",
            answer1: "Sí",
            answer2: "No",
            price: nil
        )
        XCTAssertNil(updateResult)
        XCTAssertNotNil(viewModel.capriceMutationErrorMessage)
        XCTAssertFalse(viewModel.isUpdatingCaprice)

        capriceRepository.deleteError = VotingTestError.expected
        let deleteResult = await viewModel.deleteCaprice()
        XCTAssertFalse(deleteResult)
        XCTAssertNotNil(viewModel.capriceMutationErrorMessage)
        XCTAssertFalse(viewModel.isDeletingCaprice)

        let optionalViewModel = makeViewModel(repository: voteRepository)
        let optionalUpdate = await optionalViewModel.updateCaprice(
            type: "Plan",
            question: "¿Voy a correr?",
            answer1: "Sí",
            answer2: "No",
            price: nil
        )
        let optionalDelete = await optionalViewModel.deleteCaprice()
        XCTAssertNil(optionalUpdate)
        XCTAssertFalse(optionalDelete)
    }

    private func makeViewModel(
        repository: TestVoteRepository,
        currentUserIDProvider: @escaping @MainActor () -> String? = { VotingFixture.friendID }
    ) -> ActivePollViewModel {
        ActivePollViewModel(
            caprice: VotingFixture.caprice(), repository: repository,
            castVoteUseCase: CastVoteUseCase(repository: repository, currentTimestamp: { VotingFixture.timestamp }),
            observeVotesUseCase: ObserveVotesUseCase(repository: repository),
            currentUserIDProvider: currentUserIDProvider
        )
    }

    private func startObservation(
        _ viewModel: ActivePollViewModel, repository: TestVoteRepository
    ) async -> Task<Void, Never> {
        let started = expectation(description: "Vote observation started")
        repository.onObservationStarted = { started.fulfill() }
        let task = Task { await viewModel.observeVotes() }
        await fulfillment(of: [started], timeout: 2)
        repository.onObservationStarted = nil
        return task
    }
}


@MainActor
private final class ActivePollLifecycleRepository: CapriceRepository {
    private(set) var updated: [Caprice] = []
    private(set) var deleted: [(id: String, ownerID: String)] = []
    var updateError: Error?
    var deleteError: Error?

    func save(_ caprice: Caprice) async throws -> String { caprice.id }
    func updateCaprice(_ caprice: Caprice) async throws {
        if let updateError { throw updateError }
        updated.append(caprice)
    }
    func deleteCaprice(id: String, ownerID: String) async throws {
        if let deleteError { throw deleteError }
        deleted.append((id, ownerID))
    }
    func deleteCaprices(for userID: String) async throws {}
    func getCaprices(userID: String, limit: Int) async throws -> [Caprice] { [] }
}
