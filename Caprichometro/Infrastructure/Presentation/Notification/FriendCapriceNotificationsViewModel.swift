import Foundation
import Observation

@MainActor
@Observable
final class FriendCapriceNotificationsViewModel {
    private(set) var errorMessage: String?

    private let observeUseCase: ObserveFriendCapricesUseCase
    private let getCapricesUseCase: GetCapricesUseCase
    private let notifyUseCase: NotifyFriendCapriceUseCase
    private let currentUserIDProvider: @MainActor () -> String?
    private let currentTimestampProvider: @MainActor () -> Int64

    @ObservationIgnored private var observedUserID: String?
    @ObservationIgnored private var observationVersion = 0
    @ObservationIgnored private var startTimes: [String: Int64] = [:]

    init(
        observeUseCase: ObserveFriendCapricesUseCase,
        getCapricesUseCase: GetCapricesUseCase,
        notifyUseCase: NotifyFriendCapriceUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?,
        currentTimestampProvider: @escaping @MainActor () -> Int64 = {
            Int64(Date().timeIntervalSince1970 * 1_000)
        }
    ) {
        self.observeUseCase = observeUseCase
        self.getCapricesUseCase = getCapricesUseCase
        self.notifyUseCase = notifyUseCase
        self.currentUserIDProvider = currentUserIDProvider
        self.currentTimestampProvider = currentTimestampProvider
    }

    func observe(friends: [UserProfile]) async {
        guard let userID = currentUserIDProvider() else {
            reset()
            return
        }

        if observedUserID != userID {
            reset()
            observedUserID = userID
        }

        observationVersion += 1
        let version = observationVersion
        errorMessage = nil

        let friends = friends.filter { $0.id != userID }
        let friendIDs = Set(friends.map(\.id))
        startTimes = startTimes.filter { friendIDs.contains($0.key) }

        for friend in friends where startTimes[friend.id] == nil {
            startTimes[friend.id] = currentTimestampProvider()
        }

        await withTaskGroup(of: Void.self) { group in
            for friend in friends {
                guard let startedAt = startTimes[friend.id] else { continue }

                group.addTask { @MainActor in
                    do {
                        // La escucha ya queda preparada mientras consultamos el último.
                        let updates = self.observeUseCase.execute(
                            friendID: friend.id,
                            since: startedAt
                        )
                        let finalDecisionUpdates = self.observeUseCase.observeFinalDecisions(
                            friendID: friend.id,
                            since: startedAt
                        )

                        do {
                            let latest = try await self.getCapricesUseCase.execute(
                                userID: friend.id,
                                limit: Int.max
                            )
                            let visibleCaprices = latest.filter {
                                $0.isVisibleInFriendsFeed(to: userID)
                            }
                            if let caprice = visibleCaprices.first {
                                try await self.notify(
                                    caprice,
                                    from: friend,
                                    to: userID,
                                    version: version,
                                    allowClosed: true
                                )
                            }
                            if let latestDecision = visibleCaprices
                                .filter({ $0.finalDecision != nil && $0.finalDecisionAt != nil })
                                .max(by: { ($0.finalDecisionAt ?? 0) < ($1.finalDecisionAt ?? 0) }) {
                                try await self.notifyFinalDecision(
                                    latestDecision,
                                    from: friend,
                                    to: userID,
                                    version: version
                                )
                            }
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            self.reportError(
                                error,
                                message: "No se pudo comprobar el último capricho de algunos amigos.",
                                version: version,
                                userID: userID
                            )
                        }

                        await withTaskGroup(of: Void.self) { listeners in
                            listeners.addTask { @MainActor in
                                await self.observeNewCapriceUpdates(
                                    updates,
                                    friend: friend,
                                    userID: userID,
                                    startedAt: startedAt,
                                    version: version
                                )
                            }
                            listeners.addTask { @MainActor in
                                await self.observeFinalDecisionUpdates(
                                    finalDecisionUpdates,
                                    friend: friend,
                                    userID: userID,
                                    startedAt: startedAt,
                                    version: version
                                )
                            }
                        }
                    } catch is CancellationError {
                        // La tarea de SwiftUI cancela las escuchas al salir.
                    } catch {
                        self.reportError(
                            error,
                            message: "No se pudieron activar los avisos de algunos amigos.",
                            version: version,
                            userID: userID
                        )
                    }
                }
            }
        }
    }

    private func observeNewCapriceUpdates(
        _ updates: AsyncThrowingStream<[Caprice], Error>,
        friend: UserProfile,
        userID: String,
        startedAt: Int64,
        version: Int
    ) async {
        do {
            for try await caprices in updates {
                for caprice in caprices {
                    guard caprice.timestamp > startedAt else { continue }
                    try await notify(
                        caprice,
                        from: friend,
                        to: userID,
                        version: version,
                        allowClosed: false
                    )
                }
            }
        } catch is CancellationError {
            // La tarea de SwiftUI cancela las escuchas al salir.
        } catch {
            reportError(
                error,
                message: "No se pudieron activar los avisos de algunos amigos.",
                version: version,
                userID: userID
            )
        }
    }

    private func observeFinalDecisionUpdates(
        _ updates: AsyncThrowingStream<[Caprice], Error>,
        friend: UserProfile,
        userID: String,
        startedAt: Int64,
        version: Int
    ) async {
        do {
            for try await caprices in updates {
                for caprice in caprices {
                    guard let decidedAt = caprice.finalDecisionAt,
                          decidedAt > startedAt else { continue }
                    try await notifyFinalDecision(
                        caprice,
                        from: friend,
                        to: userID,
                        version: version
                    )
                }
            }
        } catch is CancellationError {
            // La tarea de SwiftUI cancela las escuchas al salir.
        } catch {
            reportError(
                error,
                message: "No se pudieron activar los avisos de decisiones de algunos amigos.",
                version: version,
                userID: userID
            )
        }
    }

    private func notifyFinalDecision(
        _ caprice: Caprice,
        from friend: UserProfile,
        to userID: String,
        version: Int
    ) async throws {
        try Task.checkCancellation()
        guard observationVersion == version,
              currentUserIDProvider() == userID,
              caprice.userID == friend.id,
              caprice.isVisibleInFriendsFeed(to: userID) else {
            return
        }

        do {
            try await notifyUseCase.executeFinalDecision(
                for: caprice,
                authorUsername: friend.username,
                recipientUserID: userID
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            reportError(
                error,
                message: "No se pudo mostrar el aviso de una decisión. Puedes reintentarlo.",
                version: version,
                userID: userID
            )
        }
    }

    private func notify(
        _ caprice: Caprice,
        from friend: UserProfile,
        to userID: String,
        version: Int,
        allowClosed: Bool
    ) async throws {
        try Task.checkCancellation()
        guard observationVersion == version,
              currentUserIDProvider() == userID,
              caprice.userID == friend.id,
              caprice.isVisibleInFriendsFeed(to: userID) else {
            return
        }

        do {
            try await notifyUseCase.execute(
                for: caprice,
                authorUsername: friend.username,
                recipientUserID: userID,
                allowClosed: allowClosed
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            reportError(
                error,
                message: "No se pudo mostrar un aviso. Puedes reintentarlo.",
                version: version,
                userID: userID
            )
        }
    }

    private func reportError(
        _ error: Error,
        message: String,
        version: Int,
        userID: String
    ) {
        guard !Task.isCancelled,
              observationVersion == version,
              currentUserIDProvider() == userID else {
            return
        }
        let error = error as NSError
        print("[FriendCapriceNotifications] \(error.domain) (\(error.code)): \(error.localizedDescription)")
        errorMessage = message
    }

    func reset() {
        observationVersion += 1
        observedUserID = nil
        startTimes = [:]
        errorMessage = nil
    }
}
