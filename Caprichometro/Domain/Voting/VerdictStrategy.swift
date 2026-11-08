protocol VerdictStrategy: Sendable {
    func calculate(summary: VoteSummary) -> VerdictOutcome
}

struct StandardVerdictStrategy: VerdictStrategy {
    func calculate(summary: VoteSummary) -> VerdictOutcome {
        guard summary.totalCount > 0 else { return .noVotes }
        if summary.option1Count == summary.option2Count { return .tie }
        return .winner(option: summary.option1Count > summary.option2Count ? 1 : 2)
    }
}
