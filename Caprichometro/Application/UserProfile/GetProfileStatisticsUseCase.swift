@MainActor
struct GetProfileStatisticsUseCase {
    private let voteRepository: any VoteRepository

    init(voteRepository: any VoteRepository) {
        self.voteRepository = voteRepository
    }

    func execute(caprices: [Caprice], now: Int64) async throws -> ProfileDecisionStatistics {
        try Task.checkCancellation()
        let closedCaprices = caprices.filter { $0.expirationTimestamp <= now }
        let repository = voteRepository
        let calculateVerdictUseCase = CalculateVerdictUseCase()
        let verdicts = try await withThrowingTaskGroup(of: (String, VerdictResult).self) { group in
            for caprice in closedCaprices {
                group.addTask { @MainActor in
                    try Task.checkCancellation()
                    let votes = try await repository.getVotes(capriceID: caprice.id)
                    try Task.checkCancellation()
                    return (caprice.id, calculateVerdictUseCase.execute(caprice: caprice, votes: votes))
                }
            }
            var results: [String: VerdictResult] = [:]
            for try await (capriceID, verdict) in group { results[capriceID] = verdict }
            return results
        }
        let resolvedCaprices = closedCaprices.filter { caprice in
            caprice.finalDecision != nil && verdicts[caprice.id] != nil
        }
        let followedDecisionCount = resolvedCaprices.count { caprice in
            guard let winningOption = verdicts[caprice.id]?.winningOption else { return false }
            return caprice.finalDecision == winningOption
        }
        return ProfileDecisionStatistics(
            resolvedCount: resolvedCaprices.count,
            followedDecisionCount: followedDecisionCount,
            verdicts: verdicts
        )
    }
}
