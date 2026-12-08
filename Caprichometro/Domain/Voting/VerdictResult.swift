enum VerdictOutcome: Equatable, Sendable {
    case winner(option: Int)
    case tie
    case noVotes
}

struct VerdictResult: Equatable, Sendable {
    let outcome: VerdictOutcome
    let summary: VoteSummary

    var winningOption: Int? {
        if case let .winner(option) = outcome { return option }
        return nil
    }
}
