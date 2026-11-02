import Foundation
import UserNotifications

@MainActor
final class UserNotificationsCapriceRepository: CapriceNotificationRepository {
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
        content.userInfo = ["capriceID": caprice.id]

        let request = UNNotificationRequest(
            identifier: "caprice-created-\(caprice.id)",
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
        content.userInfo = ["capriceID": caprice.id]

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
