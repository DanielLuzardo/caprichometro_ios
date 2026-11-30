struct FeedPollResult: Equatable, Sendable {
    let verdict: VerdictResult
    let option1Voters: [UserProfile]
    let option2Voters: [UserProfile]

    var winningOption: Int? {
        verdict.winningOption
    }

    func voters(for option: Int) -> [UserProfile] {
        switch option {
        case 1: option1Voters
        case 2: option2Voters
        default: []
        }
    }
}
