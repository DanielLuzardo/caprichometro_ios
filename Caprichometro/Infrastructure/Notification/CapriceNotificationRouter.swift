import Foundation
import Observation

struct CapriceNotificationRoute: Identifiable, Equatable {
    let id = UUID()
    let capriceID: String
    let recipientUserID: String?
}

@MainActor
@Observable
final class CapriceNotificationRouter {
    var pendingRoute: CapriceNotificationRoute?

    func open(capriceID: String, recipientUserID: String?) {
        guard !capriceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !capriceID.contains("/") else {
            return
        }
        if let recipientUserID, recipientUserID.isEmpty { return }

        // Se conserva aunque la sesión o la vista todavía no estén preparadas.
        pendingRoute = CapriceNotificationRoute(
            capriceID: capriceID,
            recipientUserID: recipientUserID
        )
    }
}
