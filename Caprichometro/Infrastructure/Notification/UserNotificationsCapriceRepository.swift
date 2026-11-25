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
        content.title = "¡Duda en marcha! ⏳"
        content.body = "Ya queda menos para saber si es un capricho o no. ¡Tus amigos tienen 5 min!"
        content.sound = .default
        content.userInfo = ["capriceID": caprice.id, "recipientUserID": caprice.userID]

        let request = UNNotificationRequest(
            identifier: "caprice-created-\(caprice.id)",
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
        content.title = "@\(authorUsername) ha subido un capricho"
        if Date() < expirationDate {
            content.body = "\(caprice.question)\nPuedes votar hasta las \(closingTime)."
        } else {
            let closedAt = expirationDate.formatted(date: .abbreviated, time: .shortened)
            content.body = "\(caprice.question)\nLa votación cerró el \(closedAt)."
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
        content.title = "@\(authorUsername) decidió al final"
        content.body = "\(caprice.question)\nEligió «\(answer)»."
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
        content.title = "¡Votación cerrada!"
        content.body = "Ha terminado el plazo de 5 minutos para: \"\(caprice.question)\"."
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

        try await notificationCenter.add(request)
    }
}
