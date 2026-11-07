@MainActor
struct GetProfileStatisticsUseCase {
    private let voteRepository: any VoteRepository

    init(voteRepository: any VoteRepository) {
        self.voteRepository = voteRepository
    }

    func execute(caprices: [Caprice], now: Int64) async throws -> ProfileDecisionStatistics {
        try Task.checkCancellation()
        let closedIDs = caprices.filter { $0.expirationTimestamp <= now }.map(\.id)
        let repository = voteRepository
        let wins = try await withThrowingTaskGroup(of: Int.self) { group in
            for capriceID in closedIDs {
                group.addTask {
                    try Task.checkCancellation()
                    let votes = try await repository.getVotes(capriceID: capriceID)
                    try Task.checkCancellation()
                    let first = votes.filter { $0.option == 1 }.count
                    let second = votes.filter { $0.option == 2 }.count
                    return first > second ? 1 : 0
                }
            }
            var total = 0
            for try await win in group { total += win }
            return total
        }
        return ProfileDecisionStatistics(closedCount: closedIDs.count, firstOptionWins: wins)
    }
}
