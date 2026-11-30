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
    private var pendingFinalDecisionNotifications: Set<FinalDecisionNotificationKey> = []

    private struct FinalDecisionNotificationKey: Hashable {
        let userID: String
        let capriceID: String
        let decidedAt: Int64
    }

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
              caprice.isVisibleInFriendsFeed(to: recipientUserID),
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

    @discardableResult
    func executeFinalDecision(
        for caprice: Caprice,
        authorUsername: String,
        recipientUserID: String
    ) async throws -> Bool {
        try Task.checkCancellation()
        guard let finalDecision = caprice.finalDecision,
              finalDecision == 1 || finalDecision == 2,
              let decidedAt = caprice.finalDecisionAt,
              caprice.userID != recipientUserID,
              caprice.timestamp > 0,
              caprice.timestamp <= Int64.max - 300_000,
              caprice.expirationTimestamp <= currentTimestampProvider(),
              decidedAt >= caprice.expirationTimestamp,
              decidedAt <= currentTimestampProvider(),
              caprice.isVisibleInFriendsFeed(to: recipientUserID),
              !historyRepository.hasNotifiedFinalDecision(caprice, for: recipientUserID) else {
            return false
        }

        let key = FinalDecisionNotificationKey(
            userID: recipientUserID,
            capriceID: caprice.id,
            decidedAt: decidedAt
        )
        guard pendingFinalDecisionNotifications.insert(key).inserted else { return false }
        defer { pendingFinalDecisionNotifications.remove(key) }

        let isAuthorized = try await repository.requestAuthorization()
        try Task.checkCancellation()
        guard isAuthorized,
              !historyRepository.hasNotifiedFinalDecision(caprice, for: recipientUserID) else {
            return false
        }

        try await repository.showFinalDecision(
            for: caprice,
            authorUsername: authorUsername,
            recipientUserID: recipientUserID
        )
        historyRepository.markFinalDecisionNotified(caprice, for: recipientUserID)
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
