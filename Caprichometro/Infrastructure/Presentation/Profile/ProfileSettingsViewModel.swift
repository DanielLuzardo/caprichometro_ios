import Foundation
import Observation

@MainActor
@Observable
final class ProfileSettingsViewModel {
    private(set) var blockedUsers: [UserProfile] = []
    private(set) var isLoading = false
    private(set) var unblockingUserID: String?
    private(set) var errorMessage: String?

    private let getBlockedUsersUseCase: GetBlockedUsersUseCase
    private let unblockUserUseCase: UnblockUserUseCase
    private let currentUserIDProvider: @MainActor () -> String?
    @ObservationIgnored private var loadVersion = 0
    @ObservationIgnored private var loadedUserID: String?

    init(
        getBlockedUsersUseCase: GetBlockedUsersUseCase,
        unblockUserUseCase: UnblockUserUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.getBlockedUsersUseCase = getBlockedUsersUseCase
        self.unblockUserUseCase = unblockUserUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    func load() async {
        guard unblockingUserID == nil else { return }
        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            reset()
            return
        }
        loadVersion += 1
        let version = loadVersion
        if loadedUserID != userID { blockedUsers = [] }
        loadedUserID = userID
        isLoading = true
        errorMessage = nil
        defer {
            if version == loadVersion { isLoading = false }
        }

        do {
            let users = try await getBlockedUsersUseCase.execute(for: userID)
            guard isCurrentOperation(version, userID: userID) else { return }
            blockedUsers = users
        } catch is CancellationError {
            return
        } catch {
            guard isCurrentOperation(version, userID: userID) else { return }
            errorMessage = "No se pudieron cargar los usuarios bloqueados. Inténtalo de nuevo."
            log(error)
        }
    }

    @discardableResult
    func unblock(_ user: UserProfile) async -> Bool {
        guard !isLoading, unblockingUserID == nil,
              blockedUsers.contains(where: { $0.id == user.id }) else { return false }
        guard let userID = currentUserIDProvider(), userID == loadedUserID else {
            reset()
            return false
        }
        let version = loadVersion
        unblockingUserID = user.id
        errorMessage = nil
        defer {
            if version == loadVersion { unblockingUserID = nil }
        }

        do {
            try await unblockUserUseCase.execute(blockerID: userID, blockedUserID: user.id)
            guard isCurrentOperation(version, userID: userID) else { return false }
            blockedUsers.removeAll { $0.id == user.id }
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard isCurrentOperation(version, userID: userID) else { return false }
            errorMessage = "No se pudo desbloquear a este usuario. Inténtalo de nuevo."
            log(error)
            return false
        }
    }

    func reset() {
        loadVersion += 1
        loadedUserID = nil
        blockedUsers = []
        isLoading = false
        unblockingUserID = nil
        errorMessage = nil
    }

    private func isCurrentOperation(_ version: Int, userID: String) -> Bool {
        !Task.isCancelled && version == loadVersion && currentUserIDProvider() == userID
    }

    private func log(_ error: Error) {
        let error = error as NSError
        print("[ProfileSettings] \(error.domain) (\(error.code)): \(error.localizedDescription)")
    }
}
