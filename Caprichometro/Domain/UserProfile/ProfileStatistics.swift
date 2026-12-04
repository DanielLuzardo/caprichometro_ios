import Foundation

struct ProfileCapriceStatistics: Equatable, Sendable {
    let verdict: VerdictResult
    let voteCount: Int
}

enum ProfileCategory: String, CaseIterable, Hashable, Sendable {
    case purchases, plans, clothing, technology, food, travel, other

    init(capriceType: String) {
        let type = capriceType
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "es_ES"))

        if type.contains("compra") {
            self = .purchases
        } else if type.contains("plan") {
            self = .plans
        } else if type.contains("ropa") {
            self = .clothing
        } else if type.contains("tecnologia") {
            self = .technology
        } else if type.contains("comida") {
            self = .food
        } else if type.contains("viaje") {
            self = .travel
        } else {
            self = .other
        }
    }
}

struct ProfileCategoryStatistics: Equatable {
    private let counts: [ProfileCategory: Int]

    init(caprices: [Caprice]) {
        counts = caprices.reduce(into: [:]) { counts, caprice in
            counts[ProfileCategory(capriceType: caprice.type), default: 0] += 1
        }
    }

    func count(for category: ProfileCategory) -> Int { counts[category, default: 0] }
}

struct ProfileDecisionStatistics: Equatable, Sendable {
    let resolvedCount: Int
    let followedDecisionCount: Int
    let verdicts: [String: VerdictResult]
    let voteCounts: [String: Int]

    init(
        resolvedCount: Int,
        followedDecisionCount: Int,
        verdicts: [String: VerdictResult] = [:],
        voteCounts: [String: Int] = [:]
    ) {
        self.resolvedCount = resolvedCount
        self.followedDecisionCount = followedDecisionCount
        self.verdicts = verdicts
        self.voteCounts = voteCounts
    }

    // Mide las dudas resueltas en las que la decisión final del autor coincide con la opción ganadora.
    var percentage: Int {
        guard resolvedCount > 0 else { return 0 }
        return followedDecisionCount * 100 / resolvedCount
    }
}
