enum PollState: Equatable, Sendable {
    case active(remainingMillis: Int64)
    case voted(selectedOption: Int, remainingMillis: Int64, summary: VoteSummary?)
    case author(remainingMillis: Int64, summary: VoteSummary?)
    case expired(verdict: VerdictResult?)

    var remainingMillis: Int64 {
        switch self {
        case let .active(remainingMillis),
             let .voted(_, remainingMillis, _),
             let .author(remainingMillis, _): remainingMillis
        case .expired: 0
        }
    }

    var selectedOption: Int? {
        if case let .voted(option, _, _) = self { return option }
        return nil
    }

    var summary: VoteSummary? {
        switch self {
        case .active: nil
        case let .voted(_, _, summary), let .author(_, summary): summary
        case let .expired(verdict): verdict?.summary
        }
    }

    var verdict: VerdictResult? {
        if case let .expired(verdict) = self { return verdict }
        return nil
    }

    var allowsVoting: Bool {
        if case .active = self { return true }
        return false
    }

    var allowsPercentages: Bool {
        if case .active = self { return false }
        return true
    }
}
