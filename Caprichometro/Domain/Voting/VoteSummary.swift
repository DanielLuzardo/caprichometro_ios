struct VoteSummary: Equatable, Sendable {
    let option1Count: Int
    let option2Count: Int

    init(votes: [Vote]) {
        option1Count = votes.filter { $0.option == 1 }.count
        option2Count = votes.filter { $0.option == 2 }.count
    }

    var totalCount: Int { option1Count + option2Count }

    func count(for option: Int) -> Int {
        switch option {
        case 1: option1Count
        case 2: option2Count
        default: 0
        }
    }

    func percentage(for option: Int) -> Double {
        guard totalCount > 0 else { return 0 }
        return Double(count(for: option)) / Double(totalCount) * 100
    }
}
