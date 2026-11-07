import Foundation

enum DeleteAccountError: Error {
    case missingUserID
    case sessionChanged
    case cleanupFailed(Error)
    case authenticationDeletionFailed(Error)
}

@MainActor
struct DeleteAccountUseCase {
    private let authRepository: any AuthRepository
    private let userProfileRepository: any UserProfileRepository
    private let friendshipRepository: any FriendshipRepository

    init(
        authRepository: any AuthRepository,
        userProfileRepository: any UserProfileRepository,
        friendshipRepository: any FriendshipRepository
    ) {
        self.authRepository = authRepository
        self.userProfileRepository = userProfileRepository
        self.friendshipRepository = friendshipRepository
    }

    func execute(userID: String, password: String?) async throws {
        guard !userID.isEmpty else { throw DeleteAccountError.missingUserID }
        try ensureSession(userID)
        try Task.checkCancellation()
        // Confirmar la identidad antes de borrar cualquier documento.
        try await authRepository.reauthenticateForAccountDeletion(userID: userID, password: password)
        try ensureSession(userID)
        try Task.checkCancellation()

        do {
            try await friendshipRepository.deleteFriendships(for: userID)
            try ensureSession(userID)
            try await userProfileRepository.deleteProfile(for: userID)
            try ensureSession(userID)
        } catch {
            throw DeleteAccountError.cleanupFailed(error)
        }

        do {
            try await authRepository.deleteAccount(userID: userID)
        } catch {
            // Auth y Firestore no comparten una transacción: permitir reintentar.
            throw DeleteAccountError.authenticationDeletionFailed(error)
        }
    }

    private func ensureSession(_ userID: String) throws {
        guard authRepository.currentUserID == userID else {
            throw DeleteAccountError.sessionChanged
        }
    }
}
