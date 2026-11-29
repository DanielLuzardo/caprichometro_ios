import Foundation

enum ConfirmFinalDecisionError: Error {
    case notAuthor
    case invalidCaprice
    case invalidOption
    case pollStillOpen
    case noVotes
}

@MainActor
struct ConfirmFinalDecisionUseCase {
    private let repository: any FinalDecisionRepository
    private let currentTimestampProvider: @MainActor () -> Int64

    init(
        repository: any FinalDecisionRepository,
        currentTimestampProvider: @escaping @MainActor () -> Int64 = {
            Int64(Date().timeIntervalSince1970 * 1_000)
        }
    ) {
        self.repository = repository
        self.currentTimestampProvider = currentTimestampProvider
    }

    func execute(
        caprice: Caprice,
        authorID: String,
        option: Int,
        totalVotes: Int
    ) async throws -> Int64 {
        guard authorID == caprice.userID else {
            throw ConfirmFinalDecisionError.notAuthor
        }
        guard caprice.timestamp > 0,
              caprice.timestamp <= Int64.max - 300_000 else {
            throw ConfirmFinalDecisionError.invalidCaprice
        }
        guard option == 1 || option == 2 else {
            throw ConfirmFinalDecisionError.invalidOption
        }
        guard totalVotes > 0 else {
            throw ConfirmFinalDecisionError.noVotes
        }

        let decidedAt = currentTimestampProvider()
        guard decidedAt >= caprice.expirationTimestamp else {
            throw ConfirmFinalDecisionError.pollStillOpen
        }

        try await repository.setFinalDecision(
            capriceID: caprice.id,
            authorID: authorID,
            option: option,
            decidedAt: decidedAt
        )
        return decidedAt
    }
}
