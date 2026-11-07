import Foundation
import Observation

@MainActor
@Observable
final class ProfileViewModel {
    private(set) var profile: UserProfile?
    private(set) var caprices: [Caprice] = []
    private(set) var isLoading = false
    private(set) var isLoadingMemories = false
    private(set) var errorMessage: String?
    private(set) var memoriesErrorMessage: String?

    private let getUserProfileUseCase: GetUserProfileUseCase
    private let getCapricesUseCase: GetCapricesUseCase
    private let currentUserIDProvider: @MainActor () -> String?
    @ObservationIgnored private var loadVersion = 0

    init(
        getUserProfileUseCase: GetUserProfileUseCase,
        getCapricesUseCase: GetCapricesUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.getUserProfileUseCase = getUserProfileUseCase
        self.getCapricesUseCase = getCapricesUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    func load() async {
        loadVersion += 1
        let version = loadVersion
        errorMessage = nil
        memoriesErrorMessage = nil

        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            profile = nil
            caprices = []
            isLoading = false
            isLoadingMemories = false
            errorMessage = "Inicia sesión para ver tu perfil."
            return
        }

        if profile?.id != userID {
            profile = nil
            caprices = []
        }
        isLoading = true
        isLoadingMemories = true

        async let profileLoad: Void = loadProfile(userID: userID, version: version)
        async let memoriesLoad: Void = loadMemories(userID: userID, version: version)
        _ = await (profileLoad, memoriesLoad)
    }

    private func isCurrentLoad(userID: String, version: Int) -> Bool {
        !Task.isCancelled && version == loadVersion && currentUserIDProvider() == userID
    }

    private func loadProfile(userID: String, version: Int) async {
        defer {
            if version == loadVersion {
                isLoading = false
            }
        }

        do {
            let loadedProfile = try await getUserProfileUseCase.execute(userID: userID)
            try Task.checkCancellation()
            guard isCurrentLoad(userID: userID, version: version) else { return }
            profile = loadedProfile
        } catch is CancellationError {
            // Salir de la pestaña cancela la carga sin mostrar un error.
        } catch {
            guard isCurrentLoad(userID: userID, version: version) else { return }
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

    private func loadMemories(userID: String, version: Int) async {
        defer {
            if version == loadVersion {
                isLoadingMemories = false
            }
        }

        do {
            let loadedCaprices = try await getCapricesUseCase.execute(userID: userID, limit: 50)
            try Task.checkCancellation()
            guard isCurrentLoad(userID: userID, version: version) else { return }
            caprices = loadedCaprices
        } catch is CancellationError {
            // La cancelación conserva los recuerdos ya visibles.
        } catch {
            guard isCurrentLoad(userID: userID, version: version) else { return }
            let nsError = error as NSError
            print("[ProfileMemories] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            memoriesErrorMessage = "No se pudieron cargar tus recuerdos. Inténtalo de nuevo."
        }
    }
}
