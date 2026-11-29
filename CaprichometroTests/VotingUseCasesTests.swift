import XCTest
@testable import Caprichometro

@MainActor
final class VotingUseCasesTests: XCTestCase {
    func testFriendCanVoteForEitherOptionOnActiveCaprice() async throws {
        for option in [1, 2] {
            let repository = TestVoteRepository()
            let useCase = makeCastVoteUseCase(repository: repository)

            let vote = try await useCase.execute(
                caprice: VotingFixture.caprice(), voterID: VotingFixture.friendID, option: option
            )

            XCTAssertEqual(vote, VotingFixture.vote(option: option))
            XCTAssertEqual(repository.votes, [vote])
            XCTAssertEqual(repository.castVoteCallCount, 1)
        }
    }

    func testAuthorCannotVoteOnOwnCaprice() async {
        await assertVoteRejected(voterID: VotingFixture.authorID, expectedError: .ownCaprice)
    }

    func testExpiredCapriceRejectsVote() async {
        await assertVoteRejected(now: VotingFixture.timestamp + 400_000, expectedError: .pollClosed)
    }

    func testVoteAtExactDeadlineIsRejected() async {
        await assertVoteRejected(now: VotingFixture.timestamp + 300_000, expectedError: .pollClosed)
    }

    func testVoteOneMillisecondBeforeDeadlineIsAccepted() async throws {
        let repository = TestVoteRepository()
        let useCase = makeCastVoteUseCase(repository: repository, now: VotingFixture.timestamp + 299_999)

        let vote = try await useCase.execute(
            caprice: VotingFixture.caprice(), voterID: VotingFixture.friendID, option: 1
        )

        XCTAssertEqual(vote.timestamp, VotingFixture.timestamp + 299_999)
        XCTAssertEqual(repository.votes.count, 1)
    }

    func testMissingSessionRejectsVoteWithoutCallingRepository() async {
        await assertVoteRejected(voterID: "", expectedError: .missingUserID)
    }

    func testMissingCapriceOrAuthorIDRejectsVote() async {
        for caprice in [VotingFixture.caprice(id: ""), VotingFixture.caprice(userID: "")] {
            await assertVoteRejected(caprice: caprice, expectedError: .invalidCaprice)
        }
    }

    func testOptionsOutsideOneAndTwoAreRejected() async {
        for option in [0, 3] {
            await assertVoteRejected(option: option, expectedError: .invalidOption)
        }
    }

    func testRepositoryRejectionIsPropagatedWithoutStoringVote() async {
        for error in [CastVoteError.notFriends, .userBlocked] {
            let repository = TestVoteRepository()
            repository.castVoteError = error
            do {
                _ = try await makeCastVoteUseCase(repository: repository).execute(
                    caprice: VotingFixture.caprice(), voterID: VotingFixture.friendID, option: 1
                )
                XCTFail("Expected the repository rejection to reach the caller")
            } catch let received as CastVoteError {
                XCTAssertEqual(received, error)
            } catch {
                XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(repository.castVoteCallCount, 1)
            XCTAssertTrue(repository.votes.isEmpty)
        }
    }

    func testObserveVotesDeliversStoredVotesForRequestedCaprice() async throws {
        let repository = TestVoteRepository()
        repository.votes = [VotingFixture.vote(voterID: "friend-1"), VotingFixture.vote(option: 2, voterID: "friend-2")]
        let stream = try ObserveVotesUseCase(repository: repository).execute(capriceID: VotingFixture.capriceID)
        let stored = try await repository.getVotes(capriceID: VotingFixture.capriceID)
        repository.emit(stored)
        var iterator = stream.makeAsyncIterator()

        let received = try await iterator.next()

        XCTAssertEqual(received, repository.votes)
        XCTAssertEqual(repository.observedCapriceIDs, [VotingFixture.capriceID])
    }

    func testObserveVotesDeliversSuccessiveSnapshotsIncludingConfirmedEmptyList() async throws {
        let repository = TestVoteRepository()
        let stream = try ObserveVotesUseCase(repository: repository).execute(capriceID: VotingFixture.capriceID)
        var iterator = stream.makeAsyncIterator()
        repository.emit([])
        repository.emit([VotingFixture.vote()])

        let first = try await iterator.next()
        let second = try await iterator.next()

        XCTAssertEqual(first, [])
        XCTAssertEqual(second, [VotingFixture.vote()])
    }

    func testEmptyCapriceIDDoesNotStartObservation() {
        let repository = TestVoteRepository()
        XCTAssertThrowsError(try ObserveVotesUseCase(repository: repository).execute(capriceID: "")) {
            XCTAssertEqual($0 as? CastVoteError, .invalidCaprice)
        }
        XCTAssertTrue(repository.observedCapriceIDs.isEmpty)
    }

    func testObservationFailureReachesCaller() async {
        let repository = TestVoteRepository()
        do {
            let stream = try ObserveVotesUseCase(repository: repository).execute(capriceID: VotingFixture.capriceID)
            repository.finish(throwing: VotingTestError.expected)
            var iterator = stream.makeAsyncIterator()
            _ = try await iterator.next()
            XCTFail("Expected the stream error")
        } catch {
            XCTAssertTrue(error is VotingTestError)
        }
    }

    func testMajorityForFirstOptionProducesWinnerAndPercentages() {
        let result = calculate([
            VotingFixture.vote(voterID: "friend-1"),
            VotingFixture.vote(voterID: "friend-2"),
            VotingFixture.vote(option: 2, voterID: "friend-3")
        ])
        XCTAssertEqual(result.outcome, .winner(option: 1))
        XCTAssertEqual(result.winningOption, 1)
        XCTAssertEqual(result.summary.totalCount, 3)
        XCTAssertEqual(result.summary.percentage(for: 1), 200.0 / 3, accuracy: 0.001)
        XCTAssertEqual(result.summary.percentage(for: 2), 100.0 / 3, accuracy: 0.001)
    }

    func testMajorityForSecondOptionProducesSecondWinner() {
        let result = calculate([
            VotingFixture.vote(option: 2, voterID: "friend-1"),
            VotingFixture.vote(option: 2, voterID: "friend-2"),
            VotingFixture.vote(voterID: "friend-3")
        ])
        XCTAssertEqual(result.outcome, .winner(option: 2))
        XCTAssertEqual(result.summary.count(for: 2), 2)
    }

    func testTieHasNoWinningOptionAndEqualPercentages() {
        let result = calculate([VotingFixture.vote(), VotingFixture.vote(option: 2, voterID: "friend-2")])
        XCTAssertEqual(result.outcome, .tie)
        XCTAssertNil(result.winningOption)
        XCTAssertEqual(result.summary.percentage(for: 1), 50)
        XCTAssertEqual(result.summary.percentage(for: 2), 50)
    }

    func testNoVotesProducesNoWinnerAndZeroPercentages() {
        let result = calculate([])
        XCTAssertEqual(result.outcome, .noVotes)
        XCTAssertNil(result.winningOption)
        XCTAssertEqual(result.summary.totalCount, 0)
        XCTAssertEqual(result.summary.percentage(for: 1), 0)
        XCTAssertEqual(result.summary.percentage(for: 2), 0)
    }

    func testVerdictIgnoresOtherCapricesAndInvalidOptions() {
        let result = calculate([
            VotingFixture.vote(),
            VotingFixture.vote(option: 2, voterID: "other", capriceID: "other-caprice"),
            VotingFixture.vote(option: 0, voterID: "invalid-1"),
            VotingFixture.vote(option: 3, voterID: "invalid-2")
        ])
        XCTAssertEqual(result.outcome, .winner(option: 1))
        XCTAssertEqual(result.summary.totalCount, 1)
        XCTAssertEqual(result.summary.percentage(for: 1), 100)
    }

    private func makeCastVoteUseCase(
        repository: TestVoteRepository, now: Int64 = VotingFixture.timestamp
    ) -> CastVoteUseCase {
        CastVoteUseCase(repository: repository, currentTimestamp: { now })
    }

    private func calculate(_ votes: [Vote]) -> VerdictResult {
        CalculateVerdictUseCase().execute(caprice: VotingFixture.caprice(), votes: votes)
    }

    private func assertVoteRejected(
        caprice: Caprice? = nil,
        voterID: String = VotingFixture.friendID,
        option: Int = 1,
        now: Int64 = VotingFixture.timestamp,
        expectedError: CastVoteError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let repository = TestVoteRepository()
        do {
            _ = try await makeCastVoteUseCase(repository: repository, now: now).execute(
                caprice: caprice ?? VotingFixture.caprice(), voterID: voterID, option: option
            )
            XCTFail("Expected the vote to be rejected", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? CastVoteError, expectedError, file: file, line: line)
        }
        XCTAssertEqual(repository.castVoteCallCount, 0, file: file, line: line)
        XCTAssertTrue(repository.votes.isEmpty, file: file, line: line)
    }
}
