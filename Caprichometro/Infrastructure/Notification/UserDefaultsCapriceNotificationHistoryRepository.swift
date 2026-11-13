import Foundation

@MainActor
final class UserDefaultsCapriceNotificationHistoryRepository:
    CapriceNotificationHistoryRepository {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func lastNotifiedCaprice(
        for userID: String,
        from friendID: String
    ) -> CapriceNotificationCheckpoint? {
        guard
            let history = defaults.dictionary(forKey: storageKey(for: userID)),
            let entry = history[friendID] as? [String: Any],
            let capriceID = entry["capriceID"] as? String,
            let timestamp = entry["timestamp"] as? NSNumber
        else {
            return nil
        }

        return CapriceNotificationCheckpoint(
            capriceID: capriceID,
            timestamp: timestamp.int64Value
        )
    }

    func markNotified(_ caprice: Caprice, for userID: String) {
        if let checkpoint = lastNotifiedCaprice(for: userID, from: caprice.userID),
           !checkpoint.isBefore(caprice) {
            return
        }

        let key = storageKey(for: userID)
        var history = defaults.dictionary(forKey: key) ?? [:]
        history[caprice.userID] = [
            "capriceID": caprice.id,
            "timestamp": NSNumber(value: caprice.timestamp)
        ]
        defaults.set(history, forKey: key)
    }

    func hasNotifiedFinalDecision(_ caprice: Caprice, for userID: String) -> Bool {
        guard let decidedAt = caprice.finalDecisionAt,
              let history = defaults.dictionary(forKey: finalDecisionStorageKey(for: userID)),
              let savedAt = history[caprice.id] as? NSNumber else {
            return false
        }
        return savedAt.int64Value >= decidedAt
    }

    func markFinalDecisionNotified(_ caprice: Caprice, for userID: String) {
        guard let decidedAt = caprice.finalDecisionAt,
              !hasNotifiedFinalDecision(caprice, for: userID) else {
            return
        }
        let key = finalDecisionStorageKey(for: userID)
        var history = defaults.dictionary(forKey: key) ?? [:]
        history[caprice.id] = NSNumber(value: decidedAt)
        defaults.set(history, forKey: key)
    }

    private func finalDecisionStorageKey(for userID: String) -> String {
        "friend-final-decision-notification-history.\(userID)"
    }

    private func storageKey(for userID: String) -> String {
        "friend-caprice-notification-history.\(userID)"
    }
}
