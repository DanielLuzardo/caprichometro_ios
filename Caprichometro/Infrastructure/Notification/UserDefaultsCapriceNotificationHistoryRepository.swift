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

    private func storageKey(for userID: String) -> String {
        "friend-caprice-notification-history.\(userID)"
    }
}
