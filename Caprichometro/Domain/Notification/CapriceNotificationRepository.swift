@MainActor
protocol CapriceNotificationRepository: AnyObject {
    func requestAuthorization() async throws -> Bool

    func showCapriceCreated(
        for caprice: Caprice
    ) async throws

    func showComment(
        _ comment: CapriceComment,
        recipientUserID: String
    ) async throws

    func schedulePollExpiration(
        for caprice: Caprice
    ) async throws

    func cancelCapriceNotifications(capriceID: String)
}

extension CapriceNotificationRepository {
    func cancelCapriceNotifications(capriceID: String) {}
}
