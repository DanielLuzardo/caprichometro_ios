import Foundation
import Observation

@MainActor
@Observable
final class ProfileSettingsViewModel {
    private(set) var blockedUsers: [UserProfile] = []
    private(set) var isLoading = false
    private(set) var unblockingUserID: String?
    private(set) var errorMessage: String?
    private(set) var isDeletingAccount = false
    private(set) var accountDeletionErrorMessage: String?
    let requiresPasswordForDeletion: Bool

    private let getBlockedUsersUseCase: GetBlockedUsersUseCase
    private let unblockUserUseCase: UnblockUserUseCase
    private let deleteAccountUseCase: DeleteAccountUseCase
    private let currentUserIDProvider: @MainActor () -> String?
    @ObservationIgnored private var loadVersion = 0
    @ObservationIgnored private var loadedUserID: String?

    init(
        getBlockedUsersUseCase: GetBlockedUsersUseCase,
        unblockUserUseCase: UnblockUserUseCase,
        deleteAccountUseCase: DeleteAccountUseCase,
        requiresPasswordForDeletion: Bool,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.getBlockedUsersUseCase = getBlockedUsersUseCase
        self.unblockUserUseCase = unblockUserUseCase
        self.deleteAccountUseCase = deleteAccountUseCase
        self.requiresPasswordForDeletion = requiresPasswordForDeletion
        self.currentUserIDProvider = currentUserIDProvider
    }

    func load() async {
        guard unblockingUserID == nil, !isDeletingAccount else { return }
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
        guard !isLoading, !isDeletingAccount, unblockingUserID == nil,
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

    @discardableResult
    func deleteAccount(password: String?) async -> Bool {
        guard !isDeletingAccount, unblockingUserID == nil else { return false }
        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            accountDeletionErrorMessage = "Vuelve a iniciar sesión para eliminar la cuenta."
            return false
        }
        loadVersion += 1
        let version = loadVersion
        isLoading = false
        isDeletingAccount = true
        accountDeletionErrorMessage = nil
        defer {
            if version == loadVersion { isDeletingAccount = false }
        }

        do {
            try await deleteAccountUseCase.execute(userID: userID, password: password)
            guard version == loadVersion else { return false }
            blockedUsers = []
            return true
        } catch AuthenticationError.cancelled {
            return false
        } catch is CancellationError {
            return false
        } catch {
            guard isCurrentOperation(version, userID: userID) else { return false }
            accountDeletionErrorMessage = deletionMessage(for: error)
            log(error)
            return false
        }
    }

    private func deletionMessage(for error: Error) -> String {
        if let error = error as? DeleteAccountError {
            switch error {
            case .missingUserID, .sessionChanged:
                return "La sesión ha cambiado. Vuelve a iniciar sesión antes de eliminar la cuenta."
            case .cleanupFailed:
                return "No se pudo completar el borrado. Puede haberse eliminado parte de tus datos. Vuelve a intentarlo para completar la limpieza."
            case .authenticationDeletionFailed:
                return "Se completó la limpieza de caprichos, votos asociados, bloqueos creados, amistades y perfil, pero la cuenta sigue activa. Vuelve a intentarlo para completar el borrado."
            }
        }
        switch error as? AuthenticationError {
        case .invalidCredentials:
            return "No se pudo confirmar tu identidad. Revisa la contraseña o utiliza la misma cuenta de Google."
        case .requiresRecentLogin:
            return "Firebase necesita confirmar tu identidad de nuevo. Vuelve a intentarlo."
        case .network:
            return "No se pudo conectar. Comprueba tu conexión e inténtalo de nuevo."
        case .tooManyRequests:
            return "Demasiados intentos. Espera un momento y vuelve a intentarlo."
        default:
            return "No se pudo eliminar la cuenta. Inténtalo de nuevo."
        }
    }

    func reset() {
        loadVersion += 1
        loadedUserID = nil
        isDeletingAccount = false
        accountDeletionErrorMessage = nil
        blockedUsers = []
        isLoading = false
        unblockingUserID = nil
        errorMessage = nil
    }

    private func isCurrentOperation(_ version: Int, userID: String) -> Bool {
        !Task.isCancelled && version == loadVersion && currentUserIDProvider() == userID
    }

    private func log(_ error: Error) {
        let underlyingError: Error
        switch error {
        case DeleteAccountError.cleanupFailed(let cause),
             DeleteAccountError.authenticationDeletionFailed(let cause):
            underlyingError = cause
        default:
            underlyingError = error
        }
        let error = underlyingError as NSError
        print("[ProfileSettings] \(error.domain) (\(error.code)): \(error.localizedDescription)")
    }
}
