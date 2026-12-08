import Foundation

@MainActor
struct ScheduleCapriceNotificationsUseCase {
    private let repository: any CapriceNotificationRepository

    init(repository: any CapriceNotificationRepository) {
        self.repository = repository
    }

    func execute(for caprice: Caprice) async throws {
        let isAuthorized = try await repository.requestAuthorization()

        guard isAuthorized else { return }

        try await repository.schedulePollExpiration(for: caprice)

        let currentTimestamp = Int64(
            Date().timeIntervalSince1970 * 1_000
        )

        guard currentTimestamp < caprice.expirationTimestamp else {
            return
        }

        try await repository.showCapriceCreated(for: caprice)
    }
}
