@MainActor
struct GetProfileStatisticsUseCase {
    private let voteRepository: any VoteRepository

    init(voteRepository: any VoteRepository) {
        self.voteRepository = voteRepository
    }

    func execute(caprice: Caprice) async throws -> ProfileCapriceStatistics {
        try Task.checkCancellation()
        let votes = try await voteRepository.getVotes(capriceID: caprice.id)
        try Task.checkCancellation()
        let verdict = CalculateVerdictUseCase().execute(caprice: caprice, votes: votes)
        return ProfileCapriceStatistics(verdict: verdict, voteCount: votes.count)
    }
}
