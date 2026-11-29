struct CalculateVerdictUseCase {
    private let strategy: any VerdictStrategy

    init(strategy: any VerdictStrategy = StandardVerdictStrategy()) {
        self.strategy = strategy
    }

    func execute(caprice: Caprice, votes: [Vote]) -> VerdictResult {
        let summary = VoteSummary(votes: votes.filter { $0.capriceID == caprice.id })
        return VerdictResult(outcome: strategy.calculate(summary: summary), summary: summary)
    }
}
