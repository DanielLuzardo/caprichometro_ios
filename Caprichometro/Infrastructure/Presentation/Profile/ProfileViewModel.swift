import Foundation
import Observation

@MainActor
@Observable
final class ProfileViewModel {
    private(set) var profile: UserProfile?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let getUserProfileUseCase: GetUserProfileUseCase
    private let currentUserIDProvider: @MainActor () -> String?
    @ObservationIgnored private var loadVersion = 0

    init(
        getUserProfileUseCase: GetUserProfileUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.getUserProfileUseCase = getUserProfileUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    func load() async {
        loadVersion += 1
        let version = loadVersion
        errorMessage = nil

        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            profile = nil
            isLoading = false
            errorMessage = "Inicia sesión para ver tu perfil."
            return
        }

        if profile?.id != userID {
            profile = nil
        }
        isLoading = true
        defer {
            if version == loadVersion {
                isLoading = false
            }
        }

        do {
            let loadedProfile = try await getUserProfileUseCase.execute(userID: userID)
            try Task.checkCancellation()

            guard version == loadVersion, currentUserIDProvider() == userID else {
                return
            }
            profile = loadedProfile
        } catch is CancellationError {
            // Salir de la pestaña cancela la carga sin mostrar un error.
        } catch {
            guard !Task.isCancelled, version == loadVersion,
                  currentUserIDProvider() == userID else {
                return
            }

            switch error {
            case GetUserProfileError.profileNotFound:
                errorMessage = "No se encontró tu perfil."
            default:
                let nsError = error as NSError
                print("[Profile] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
                errorMessage = "No se pudo cargar tu perfil. Inténtalo de nuevo."
            }
        }
    }
}
