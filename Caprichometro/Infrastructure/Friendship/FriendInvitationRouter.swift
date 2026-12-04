import Foundation
import Observation

@MainActor
@Observable
final class FriendInvitationRouter {
    private(set) var pendingSearchUsername: String?
    @ObservationIgnored private let defaults: UserDefaults
    private static let searchStorageKey = "pendingFriendSearchUsername"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // El canje automático se ha retirado; no restaurar sus tokens anteriores.
        defaults.removeObject(forKey: "pendingFriendInvitationToken")
        if let username = defaults.string(forKey: Self.searchStorageKey),
           UsernameRules.isValid(username) {
            pendingSearchUsername = UsernameRules.normalize(username)
        }
    }

    @discardableResult
    func open(_ url: URL) -> Bool {
        guard let username = FriendInvitationLink.username(from: url) else { return false }
        pendingSearchUsername = username
        defaults.set(username, forKey: Self.searchStorageKey)
        return true
    }

    func clearSearch(username: String) {
        guard pendingSearchUsername == username else { return }
        pendingSearchUsername = nil
        defaults.removeObject(forKey: Self.searchStorageKey)
    }
}
