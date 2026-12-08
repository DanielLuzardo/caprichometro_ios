struct CapriceNotificationCheckpoint: Equatable {
    let capriceID: String
    let timestamp: Int64

    func isBefore(_ caprice: Caprice) -> Bool {
        timestamp < caprice.timestamp
            || (timestamp == caprice.timestamp && capriceID < caprice.id)
    }
}

@MainActor
protocol CapriceNotificationHistoryRepository: AnyObject {
    func lastNotifiedCaprice(
        for userID: String,
        from friendID: String
    ) -> CapriceNotificationCheckpoint?

    func markNotified(_ caprice: Caprice, for userID: String)
    func hasNotifiedFinalDecision(_ caprice: Caprice, for userID: String) -> Bool
    func markFinalDecisionNotified(_ caprice: Caprice, for userID: String)
}
