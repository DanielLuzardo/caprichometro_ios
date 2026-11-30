import Foundation

@MainActor
enum SessionDataCleanup {
    static func execute(
        previousUserID: String?,
        capriceMediaStore: CapriceMediaStore?,
        userAvatarStore: UserAvatarStore?,
        friendRequestsViewModel: FriendRequestsViewModel?,
        notificationRouter: CapriceNotificationRouter?,
        inviteNavigationRouter: InviteNavigationRouter?
    ) {
        CapriceComposition.clearSessionCaches()
        CapriceFeedViewModel.clearPersistedViewerLocation(for: previousUserID)

        capriceMediaStore?.clearCache()
        userAvatarStore?.clearSession()
        friendRequestsViewModel?.stopObserving()
        notificationRouter?.pendingRoute = nil
        inviteNavigationRouter?.clearPendingInvite()
    }
}
