@MainActor
protocol FriendCapriceNotificationRepository: AnyObject {
    func requestAuthorization() async throws -> Bool

    func showFriendCaprice(
        for caprice: Caprice,
        authorUsername: String,
        recipientUserID: String
    ) async throws
}
