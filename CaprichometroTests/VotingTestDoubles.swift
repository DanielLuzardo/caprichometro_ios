import Foundation
@testable import Caprichometro

enum VotingTestError: Error {
    case expected
}

// Sustituye a Firestore: las pruebas solo leen y escriben en memoria.
@MainActor
final class TestVoteRepository: VoteRepository {
    var votes: [Vote] = []
    var castVoteError: Error?
    var getUserVoteError: Error?
    var getVotesError: Error?
    var castVoteHandler: (@MainActor (Vote) async throws -> Vote)?
    var onObservationStarted: (() -> Void)?
    var onObservationTerminated: (@Sendable () -> Void)?
    private(set) var castVoteCallCount = 0
    private(set) var getUserVoteCallCount = 0
    private(set) var observedCapriceIDs: [String] = []
    private var continuations: [String: [AsyncThrowingStream<[Vote], Error>.Continuation]] = [:]

    func castVote(_ vote: Vote) async throws -> Vote {
        castVoteCallCount += 1
        if let castVoteHandler { return try await castVoteHandler(vote) }
        if let castVoteError { throw castVoteError }
        // El contrato iOS conserva el voto confirmado si ya existía.
        if let existing = votes.first(where: {
            $0.capriceID == vote.capriceID && $0.voterID == vote.voterID
        }) { return existing }
        votes.append(vote)
        return vote
    }

    func updateVote(_ vote: Vote) async throws -> Vote {
        castVoteCallCount += 1
        if let castVoteError { throw castVoteError }
        guard let index = votes.firstIndex(where: {
            $0.capriceID == vote.capriceID && $0.voterID == vote.voterID
        }) else { throw CastVoteError.voteNotFound }
        votes[index] = vote
        return vote
    }

    func getUserVote(capriceID: String, voterID: String) async throws -> Vote? {
        getUserVoteCallCount += 1
        if let getUserVoteError { throw getUserVoteError }
        return votes.first { $0.capriceID == capriceID && $0.voterID == voterID }
    }

    func getVotes(capriceID: String) async throws -> [Vote] {
        if let getVotesError { throw getVotesError }
        return votes.filter { $0.capriceID == capriceID }
    }

    func observeVotes(capriceID: String) -> AsyncThrowingStream<[Vote], Error> {
        observedCapriceIDs.append(capriceID)
        return AsyncThrowingStream { continuation in
            continuations[capriceID, default: []].append(continuation)
            let terminated = onObservationTerminated
            continuation.onTermination = { _ in terminated?() }
            onObservationStarted?()
        }
    }

    func emit(_ votes: [Vote], capriceID: String = VotingFixture.capriceID) {
        for continuation in continuations[capriceID, default: []] {
            continuation.yield(votes)
        }
    }

    func finish(throwing error: Error, capriceID: String = VotingFixture.capriceID) {
        for continuation in continuations.removeValue(forKey: capriceID) ?? [] {
            continuation.finish(throwing: error)
        }
    }
}

@MainActor
final class TestVotingSession {
    var userID: String?

    init(userID: String?) { self.userID = userID }
}

@MainActor
enum VotingFixture {
    nonisolated static let timestamp: Int64 = 1_700_000_000_000
    nonisolated static let capriceID = "caprice-1"
    nonisolated static let authorID = "author"
    nonisolated static let friendID = "friend"

    static func caprice(
        id: String = capriceID,
        userID: String = authorID,
        timestamp: Int64 = timestamp
    ) -> Caprice {
        Caprice(
            id: id, userID: userID, type: "Compra",
            question: "¿Me compro estos zapatos?",
            answer1: "Sí, cómpralos", answer2: "No, mejor ahorra",
            timestamp: timestamp
        )
    }

    static func vote(
        option: Int = 1,
        voterID: String = friendID,
        capriceID: String = capriceID
    ) -> Vote {
        Vote(capriceID: capriceID, voterID: voterID, option: option, timestamp: timestamp)
    }

    static func date(offsetMillis: Int64 = 0) -> Date {
        Date(timeIntervalSince1970: Double(timestamp + offsetMillis) / 1_000)
    }
}
