import Foundation

@MainActor
final class NotifyFriendCapriceUseCase {
    private let repository: any FriendCapriceNotificationRepository
    private let historyRepository: any CapriceNotificationHistoryRepository
    private let currentTimestampProvider: @MainActor () -> Int64

    private struct NotificationKey: Hashable {
        let userID: String
        let capriceID: String
    }

    private var pendingNotifications: Set<NotificationKey> = []

    init(
        repository: any FriendCapriceNotificationRepository,
        historyRepository: any CapriceNotificationHistoryRepository,
        currentTimestampProvider: @escaping @MainActor () -> Int64 = {
            Int64(Date().timeIntervalSince1970 * 1_000)
        }
    ) {
        self.repository = repository
        self.historyRepository = historyRepository
        self.currentTimestampProvider = currentTimestampProvider
    }

    @discardableResult
    func execute(
        for caprice: Caprice,
        authorUsername: String,
        recipientUserID: String,
        allowClosed: Bool = false
    ) async throws -> Bool {
        try Task.checkCancellation()
        guard caprice.userID != recipientUserID,
              !caprice.id.isEmpty,
              caprice.timestamp > 0,
              caprice.timestamp <= Int64.max - 300_000,
              allowClosed || currentTimestampProvider() < caprice.expirationTimestamp,
              !hasNotified(caprice, for: recipientUserID) else {
            return false
        }

        let key = NotificationKey(userID: recipientUserID, capriceID: caprice.id)
        guard pendingNotifications.insert(key).inserted else { return false }
        defer { pendingNotifications.remove(key) }

        let isAuthorized = try await repository.requestAuthorization()
        try Task.checkCancellation()

        // Tras el permiso, comprobamos de nuevo el plazo y los avisos ya entregados.
        guard isAuthorized,
              allowClosed || currentTimestampProvider() < caprice.expirationTimestamp,
              !hasNotified(caprice, for: recipientUserID) else {
            return false
        }

        try await repository.showFriendCaprice(
            for: caprice,
            authorUsername: authorUsername,
            recipientUserID: recipientUserID
        )

        // Solo recordamos un aviso que iOS ha aceptado, también si la app sale después.
        historyRepository.markNotified(caprice, for: recipientUserID)
        return true
    }

    private func hasNotified(_ caprice: Caprice, for userID: String) -> Bool {
        guard let checkpoint = historyRepository.lastNotifiedCaprice(
            for: userID,
            from: caprice.userID
        ) else {
            return false
        }
        return !checkpoint.isBefore(caprice)
    }
}
