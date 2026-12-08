import Foundation
import UserNotifications

@MainActor
final class UserNotificationsCapriceRepository:
    CapriceNotificationRepository, FriendCapriceNotificationRepository {
    private let notificationCenter: UNUserNotificationCenter

    init(
        notificationCenter: UNUserNotificationCenter = .current()
    ) {
        self.notificationCenter = notificationCenter
    }

    func requestAuthorization() async throws -> Bool {
        try await notificationCenter.requestAuthorization(
            options: [.alert, .sound]
        )
    }

    func showCapriceCreated(
        for caprice: Caprice
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = AppLanguage.localized("notification.caprice.created.title")
        content.body = AppLanguage.localized("notification.caprice.created.body")
        content.sound = .default
        content.userInfo = ["capriceID": caprice.id, "recipientUserID": caprice.userID]

        let request = UNNotificationRequest(
            identifier: "caprice-created-\(caprice.id)",
            content: content,
            trigger: nil
        )

        try await notificationCenter.add(request)
    }

    func showComment(
        _ comment: CapriceComment,
        recipientUserID: String
    ) async throws {
        try Task.checkCancellation()
        guard comment.userID != recipientUserID else { return }

        let content = UNMutableNotificationContent()
        content.title = AppLanguage.localized("notification.comment.title")
        content.body = String.localizedStringWithFormat(
            AppLanguage.localized("notification.comment.body"),
            comment.username,
            String(comment.text.prefix(120))
        )
        content.sound = .default
        content.threadIdentifier = "caprice-comments"
        content.userInfo = [
            "capriceID": comment.capriceID,
            "recipientUserID": recipientUserID,
            "commentID": comment.id
        ]

        let request = UNNotificationRequest(
            identifier: "caprice-comment-\(comment.id)",
            content: content,
            trigger: nil
        )
        try await notificationCenter.add(request)
    }

    func showFriendCaprice(
        for caprice: Caprice,
        authorUsername: String,
        recipientUserID: String
    ) async throws {
        try Task.checkCancellation()
        let expirationDate = Date(
            timeIntervalSince1970: Double(caprice.expirationTimestamp) / 1_000
        )
        let closingTime = expirationDate.formatted(date: .omitted, time: .shortened)

        let content = UNMutableNotificationContent()
        content.title = String.localizedStringWithFormat(AppLanguage.localized("notification.friend.created.title"), authorUsername)
        if Date() < expirationDate {
            content.body = String.localizedStringWithFormat(AppLanguage.localized("notification.friend.active.body"), caprice.question, closingTime)
        } else {
            let closedAt = expirationDate.formatted(date: .abbreviated, time: .shortened)
            content.body = String.localizedStringWithFormat(AppLanguage.localized("notification.friend.closed.body"), caprice.question, closedAt)
        }
        content.sound = .default
        content.threadIdentifier = "friend-caprices"
        content.userInfo = ["capriceID": caprice.id, "recipientUserID": recipientUserID]

        let request = UNNotificationRequest(
            identifier: "friend-caprice-\(caprice.id)",
            content: content,
            trigger: nil
        )
        try await notificationCenter.add(request)
    }

    func showFinalDecision(
        for caprice: Caprice,
        authorUsername: String,
        recipientUserID: String
    ) async throws {
        try Task.checkCancellation()
        guard let option = caprice.finalDecision,
              option == 1 || option == 2,
              let decidedAt = caprice.finalDecisionAt else { return }

        let answer = option == 1 ? caprice.answer1 : caprice.answer2
        let content = UNMutableNotificationContent()
        content.title = String.localizedStringWithFormat(AppLanguage.localized("notification.friend.decision.title"), authorUsername)
        content.body = String.localizedStringWithFormat(AppLanguage.localized("notification.friend.decision.body"), caprice.question, answer)
        content.sound = .default
        content.threadIdentifier = "friend-caprices"
        content.userInfo = ["capriceID": caprice.id, "recipientUserID": recipientUserID]

        let request = UNNotificationRequest(
            identifier: "friend-final-decision-\(caprice.id)-\(decidedAt)",
            content: content,
            trigger: nil
        )
        try await notificationCenter.add(request)
    }

    func schedulePollExpiration(
        for caprice: Caprice
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = AppLanguage.localized("notification.caprice.closed.title")
        content.body = String.localizedStringWithFormat(AppLanguage.localized("notification.caprice.closed.body"), caprice.question)
        content.sound = .default
        content.userInfo = ["capriceID": caprice.id, "recipientUserID": caprice.userID]

        let expirationDate = Date(
            timeIntervalSince1970:
                Double(caprice.expirationTimestamp) / 1_000
        )
        let remainingSeconds = expirationDate.timeIntervalSinceNow

        let trigger: UNTimeIntervalNotificationTrigger?

        if remainingSeconds > 0 {
            trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: remainingSeconds,
                repeats: false
            )
        } else {
            trigger = nil
        }

        let request = UNNotificationRequest(
            identifier: "caprice-expired-\(caprice.id)",
            content: content,
            trigger: trigger
        )

        notificationCenter.removePendingNotificationRequests(
            withIdentifiers: [request.identifier]
        )
        try await notificationCenter.add(request)
    }

    func cancelCapriceNotifications(capriceID: String) {
        let identifiers = [
            "caprice-expired-\(capriceID)",
            "caprice-created-\(capriceID)"
        ]
        notificationCenter.removePendingNotificationRequests(withIdentifiers: identifiers)
        notificationCenter.removeDeliveredNotifications(withIdentifiers: identifiers)
    }
}
