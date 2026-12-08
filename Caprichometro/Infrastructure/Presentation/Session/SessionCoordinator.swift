import Foundation
import Observation

/// Coordinates session-level lifecycle events while feature ViewModels keep their own data rules.
@MainActor
@Observable
final class SessionCoordinator {
    struct SessionTransition: Equatable {
        let previousUserID: String?
    }

    private struct FeedStartupKey: Equatable {
        let userID: String
        let friends: [UserProfile]
    }

    private(set) var currentUserID: String?
    private(set) var hasResolvedSession = false
    private(set) var startupReadyUserID: String?

    @ObservationIgnored private var completedFeedStartupKey: FeedStartupKey?
    @ObservationIgnored private var runningFeedStartupKey: FeedStartupKey?
    @ObservationIgnored private var isRecoveringSession = false

    /// Returns a transition only after the first resolved session, so initial launch does not clear caches.
    func resolveSession(userID: String?) -> SessionTransition? {
        guard hasResolvedSession else {
            hasResolvedSession = true
            currentUserID = userID
            return nil
        }
        guard currentUserID != userID else { return nil }

        let transition = SessionTransition(previousUserID: currentUserID)
        currentUserID = userID
        startupReadyUserID = nil
        completedFeedStartupKey = nil
        runningFeedStartupKey = nil
        isRecoveringSession = false
        return transition
    }

    /// Starts the session's initial Friends feed once per user/friend set.
    /// Query and pagination logic stay in the feature ViewModel supplied by the caller.
    func startFriendsFeed(
        userID: String,
        friends: [UserProfile],
        operation: @MainActor () async -> Void
    ) async {
        let key = FeedStartupKey(
            userID: userID,
            friends: friends.sorted { $0.id < $1.id }
        )
        guard currentUserID == userID,
              completedFeedStartupKey != key,
              runningFeedStartupKey != key else { return }

        runningFeedStartupKey = key
        defer {
            if runningFeedStartupKey == key { runningFeedStartupKey = nil }
        }

        await operation()
        guard !Task.isCancelled,
              currentUserID == userID,
              runningFeedStartupKey == key else { return }
        completedFeedStartupKey = key
    }

    func markStartupReady(userID: String) {
        guard currentUserID == userID else { return }
        startupReadyUserID = userID
    }

    /// Serializes foreground/reconnect work and ignores stale work from a previous account.
    func runSessionRecovery(
        userID: String,
        appIsActive: Bool,
        operation: @MainActor () async -> Void
    ) async {
        guard currentUserID == userID,
              startupReadyUserID == userID,
              appIsActive,
              !isRecoveringSession else { return }

        isRecoveringSession = true
        defer { isRecoveringSession = false }
        await operation()
    }
}
