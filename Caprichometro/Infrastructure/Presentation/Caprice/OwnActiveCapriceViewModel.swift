import Foundation
import Observation

@MainActor
@Observable
final class OwnActiveCapriceViewModel {
    private(set) var profile: UserProfile?
    private(set) var activeCaprice: Caprice?
    private(set) var errorMessage: String?
    var currentUserID: String? { currentUserIDProvider() }

    private let observeUseCase: ObserveOwnActiveCapriceUseCase
    private let getProfileUseCase: GetUserProfileUseCase
    private let currentUserIDProvider: @MainActor () -> String?
    private let nowProvider: @MainActor () -> Date
    @ObservationIgnored private var loadedUserID: String?
    @ObservationIgnored private var observationVersion = 0

    init(
        observeUseCase: ObserveOwnActiveCapriceUseCase,
        getProfileUseCase: GetUserProfileUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?,
        nowProvider: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.observeUseCase = observeUseCase
        self.getProfileUseCase = getProfileUseCase
        self.currentUserIDProvider = currentUserIDProvider
        self.nowProvider = nowProvider
    }

    func observe() async {
        observationVersion += 1
        let version = observationVersion
        let userID = currentUserIDProvider()
        if loadedUserID != userID {
            profile = nil
            activeCaprice = nil
            loadedUserID = userID
        }
        errorMessage = nil
        guard let userID, !userID.isEmpty else { return }
        expireIfNeeded()

        async let profileLoad: Void = loadProfile(userID: userID, version: version)
        do {
            for try await caprice in observeUseCase.execute(userID: userID) {
                guard !Task.isCancelled, observationVersion == version,
                      currentUserIDProvider() == userID else { return }
                activeCaprice = caprice
                errorMessage = nil
            }
        } catch is CancellationError {
            // SwiftUI cancels the listener when the session goes to the background.
        } catch {
            guard !Task.isCancelled, observationVersion == version,
                  currentUserIDProvider() == userID else { return }
            errorMessage = "No se pudo comprobar tu capricho activo."
            let error = error as NSError
            print("[OwnActiveCaprice] \(error.domain) (\(error.code)): \(error.localizedDescription)")
        }
        _ = await profileLoad
    }

    func recordCreatedCaprice(_ caprice: Caprice) {
        guard caprice.userID == currentUserIDProvider(),
              let current = Self.active(caprice, at: nowProvider()) else { return }
        if let activeCaprice, activeCaprice.timestamp > current.timestamp { return }
        activeCaprice = current
    }

    func currentActiveCaprice() -> Caprice? {
        expireIfNeeded()
        return activeCaprice
    }

    func expireIfNeeded() {
        guard let caprice = activeCaprice else { return }
        activeCaprice = caprice.userID == currentUserIDProvider()
            ? Self.active(caprice, at: nowProvider())
            : nil
    }

    func waitForExpiration() async {
        guard let caprice = activeCaprice else { return }
        while activeCaprice?.id == caprice.id, !Task.isCancelled {
            let remaining = Double(caprice.expirationTimestamp) / 1_000
                - nowProvider().timeIntervalSince1970
            guard remaining > 0 else {
                expireIfNeeded()
                return
            }
            do {
                try await Task.sleep(for: .seconds(remaining))
            } catch {
                return
            }
        }
    }

    private static func active(_ caprice: Caprice, at date: Date) -> Caprice? {
        ObserveOwnActiveCapriceUseCase.latestActive(
            in: [caprice], for: caprice.userID, at: date
        )
    }

    private func loadProfile(userID: String, version: Int) async {
        do {
            let loadedProfile = try await getProfileUseCase.execute(userID: userID)
            guard !Task.isCancelled, version == observationVersion,
                  currentUserIDProvider() == userID else { return }
            profile = loadedProfile
        } catch is CancellationError {
            return
        } catch {
            // The avatar store still supplies the photo if this profile read fails.
        }
    }
}
