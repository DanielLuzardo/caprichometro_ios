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
    private(set) var isSavingBiography = false
    private(set) var biographyErrorMessage: String?

    private let getUserProfileUseCase: GetUserProfileUseCase
    private let getCapricesUseCase: GetCapricesUseCase
    private let updateBiographyUseCase: UpdateUserBiographyUseCase
    private let targetUserID: String?
    private let currentUserIDProvider: @MainActor () -> String?
    @ObservationIgnored private var loadVersion = 0
    @ObservationIgnored private var biographyVersion = 0

    init(
        getUserProfileUseCase: GetUserProfileUseCase,
        getCapricesUseCase: GetCapricesUseCase,
        updateBiographyUseCase: UpdateUserBiographyUseCase,
        targetUserID: String? = nil,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.getUserProfileUseCase = getUserProfileUseCase
        self.getCapricesUseCase = getCapricesUseCase
        self.updateBiographyUseCase = updateBiographyUseCase
        self.targetUserID = targetUserID
        self.currentUserIDProvider = currentUserIDProvider
    }

    var isOwnProfile: Bool {
        targetUserID == nil || targetUserID == currentUserIDProvider()
    }

    func load() async {
        guard !isSavingBiography else { return }
        loadVersion += 1
        let version = loadVersion
        errorMessage = nil
        memoriesErrorMessage = nil

        guard let sessionUserID = currentUserIDProvider(), !sessionUserID.isEmpty else {
            profile = nil
            caprices = []
            isLoading = false
            isLoadingMemories = false
            errorMessage = "Inicia sesión para ver tu perfil."
            return
        }

        let userID = targetUserID ?? sessionUserID
        guard !userID.isEmpty else {
            profile = nil
            caprices = []
            isLoading = false
            isLoadingMemories = false
            errorMessage = "No se encontró este perfil."
            return
        }

        if profile?.id != userID {
            profile = nil
            caprices = []
        }
        isLoading = true
        isLoadingMemories = true

        async let profileLoad: Void = loadProfile(userID: userID, sessionUserID: sessionUserID, version: version)
        async let memoriesLoad: Void = loadMemories(userID: userID, sessionUserID: sessionUserID, version: version)
        _ = await (profileLoad, memoriesLoad)
    }

    func clearBiographyError() {
        biographyErrorMessage = nil
    }

    @discardableResult
    func saveBiography(_ biography: String) async -> Bool {
        guard !isSavingBiography else { return false }
        guard isOwnProfile, let userID = currentUserIDProvider(),
              let currentProfile = profile, currentProfile.id == userID else {
            biographyErrorMessage = "Solo puedes editar la biografía de tu perfil."
            return false
        }
        biographyVersion += 1
        let version = biographyVersion
        isSavingBiography = true
        biographyErrorMessage = nil
        defer { isSavingBiography = false }

        do {
            try await updateBiographyUseCase.execute(userID: userID, biography: biography)
            guard !Task.isCancelled, version == biographyVersion,
                  currentUserIDProvider() == userID, isOwnProfile,
                  profile?.id == userID else { return false }
            profile = UserProfile(
                id: currentProfile.id,
                username: currentProfile.username,
                createdAt: currentProfile.createdAt,
                bio: biography
            )
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard !Task.isCancelled, currentUserIDProvider() == userID,
                  profile?.id == userID else { return false }
            biographyErrorMessage = "No se pudo guardar la biografía. Inténtalo de nuevo."
            let error = error as NSError
            print("[ProfileBiography] \(error.domain) (\(error.code)): \(error.localizedDescription)")
            return false
        }
    }

    private func isCurrentLoad(userID: String, sessionUserID: String, version: Int) -> Bool {
        !Task.isCancelled && version == loadVersion
            && currentUserIDProvider() == sessionUserID
            && (targetUserID ?? sessionUserID) == userID
    }

    private func loadProfile(userID: String, sessionUserID: String, version: Int) async {
        let biographyVersionAtStart = biographyVersion
        defer {
            if version == loadVersion {
                isLoading = false
            }
        }

        guard !isSavingBiography else { return }
        do {
            let loadedProfile = try await getUserProfileUseCase.execute(userID: userID)
            try Task.checkCancellation()
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }
            guard biographyVersionAtStart == biographyVersion else { return }
            profile = loadedProfile
        } catch is CancellationError {
            // Salir de la pestaña cancela la carga sin mostrar un error.
        } catch {
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version),
                  biographyVersionAtStart == biographyVersion else { return }
            switch error {
            case GetUserProfileError.profileNotFound:
                errorMessage = isOwnProfile ? "No se encontró tu perfil." : "No se encontró este perfil."
            default:
                let nsError = error as NSError
                print("[Profile] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
                errorMessage = isOwnProfile ? "No se pudo cargar tu perfil. Inténtalo de nuevo." : "No se pudo cargar este perfil. Inténtalo de nuevo."
            }
        }
    }

    private func loadMemories(userID: String, sessionUserID: String, version: Int) async {
        defer {
            if version == loadVersion {
                isLoadingMemories = false
            }
        }

        do {
            let loadedCaprices = try await getCapricesUseCase.execute(userID: userID, limit: 50)
            try Task.checkCancellation()
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }
            caprices = loadedCaprices
        } catch is CancellationError {
            // La cancelación conserva los recuerdos ya visibles.
        } catch {
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }
            let nsError = error as NSError
            print("[ProfileMemories] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            memoriesErrorMessage = isOwnProfile ? "No se pudieron cargar tus recuerdos. Inténtalo de nuevo." : "No se pudieron cargar sus recuerdos. Inténtalo de nuevo."
        }
    }
}
