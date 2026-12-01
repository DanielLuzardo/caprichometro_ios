import Foundation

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
    let closedCount: Int
    let firstOptionWins: Int
    let verdicts: [String: VerdictResult]

    init(closedCount: Int, firstOptionWins: Int, verdicts: [String: VerdictResult] = [:]) {
        self.closedCount = closedCount
        self.firstOptionWins = firstOptionWins
        self.verdicts = verdicts
    }

    // Es la misma métrica de Android: victorias de answer1 / dudas cerradas.
    var percentage: Int {
        guard closedCount > 0 else { return 0 }
        return firstOptionWins * 100 / closedCount
    }
}
