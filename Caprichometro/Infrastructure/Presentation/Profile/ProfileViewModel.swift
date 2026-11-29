import Foundation
import Observation

@MainActor
@Observable
final class ProfileViewModel {
    private static let memoriesPageSize = 18

    private(set) var profile: UserProfile?
    private(set) var caprices: [Caprice] = []
    private(set) var isLoading = false
    private(set) var isLoadingMemories = false
    private(set) var isLoadingMoreMemories = false
    private(set) var hasMoreMemories = false
    private(set) var errorMessage: String?
    private(set) var memoriesErrorMessage: String?
    private(set) var loadMoreMemoriesErrorMessage: String?
    private(set) var isSavingBiography = false
    private(set) var biographyErrorMessage: String?
    private(set) var isSavingProfilePhoto = false
    private(set) var profilePhotoErrorMessage: String?
    private(set) var decisionStatistics: ProfileDecisionStatistics?
    private(set) var isLoadingStatistics = false
    private(set) var statisticsErrorMessage: String?

    private let getUserProfileUseCase: GetUserProfileUseCase
    private let getCapricesUseCase: GetCapricesUseCase
    private let updateBiographyUseCase: UpdateUserBiographyUseCase
    private let updateUserPhotoUseCase: UpdateUserPhotoUseCase
    private let getStatisticsUseCase: GetProfileStatisticsUseCase
    private let targetUserID: String?
    private let currentUserIDProvider: @MainActor () -> String?
    @ObservationIgnored private var loadVersion = 0
    @ObservationIgnored private var biographyVersion = 0
    @ObservationIgnored private var profilePhotoVersion = 0
    @ObservationIgnored private var statisticsVersion = 0
    @ObservationIgnored private var loadedStatisticsIDs: [String]?
    @ObservationIgnored private var loadingStatisticsIDs: [String]?
    @ObservationIgnored private var memoriesLimit = ProfileViewModel.memoriesPageSize

    init(
        getUserProfileUseCase: GetUserProfileUseCase,
        getCapricesUseCase: GetCapricesUseCase,
        updateBiographyUseCase: UpdateUserBiographyUseCase,
        updateUserPhotoUseCase: UpdateUserPhotoUseCase,
        getStatisticsUseCase: GetProfileStatisticsUseCase,
        targetUserID: String? = nil,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.getUserProfileUseCase = getUserProfileUseCase
        self.getCapricesUseCase = getCapricesUseCase
        self.updateBiographyUseCase = updateBiographyUseCase
        self.updateUserPhotoUseCase = updateUserPhotoUseCase
        self.getStatisticsUseCase = getStatisticsUseCase
        self.targetUserID = targetUserID
        self.currentUserIDProvider = currentUserIDProvider
    }

    var isOwnProfile: Bool {
        targetUserID == nil || targetUserID == currentUserIDProvider()
    }

    func load() async {
        guard !isSavingBiography, !isSavingProfilePhoto else { return }
        loadVersion += 1
        statisticsVersion += 1
        loadedStatisticsIDs = nil
        loadingStatisticsIDs = nil
        memoriesLimit = Self.memoriesPageSize
        hasMoreMemories = false
        isLoadingMoreMemories = false
        loadMoreMemoriesErrorMessage = nil
        isLoadingStatistics = false
        statisticsErrorMessage = nil
        let version = loadVersion
        errorMessage = nil
        memoriesErrorMessage = nil
        loadMoreMemoriesErrorMessage = nil
        isLoadingMoreMemories = false

        guard let sessionUserID = currentUserIDProvider(), !sessionUserID.isEmpty else {
            profile = nil
            caprices = []
            decisionStatistics = nil
            isLoading = false
            isLoadingMemories = false
            errorMessage = "Inicia sesión para ver tu perfil."
            return
        }

        let userID = targetUserID ?? sessionUserID
        guard !userID.isEmpty else {
            profile = nil
            caprices = []
            decisionStatistics = nil
            isLoading = false
            isLoadingMemories = false
            errorMessage = "No se encontró este perfil."
            return
        }

        if profile?.id != userID {
            profile = nil
            caprices = []
            decisionStatistics = nil
            memoriesLimit = Self.memoriesPageSize
            hasMoreMemories = false
            loadMoreMemoriesErrorMessage = nil
        }
        isLoading = true
        isLoadingMemories = true

        async let profileLoad: Void = loadProfile(userID: userID, sessionUserID: sessionUserID, version: version)
        async let memoriesLoad: Void = loadMemories(userID: userID, sessionUserID: sessionUserID, version: version)
        _ = await (profileLoad, memoriesLoad)
        guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version),
              profile?.id == userID else { return }
        await loadStatistics(at: Date())
    }

    var categoryStatistics: ProfileCategoryStatistics {
        ProfileCategoryStatistics(caprices: caprices)
    }

    func loadMoreMemories() async {
        guard !isLoading, !isLoadingMemories, !isLoadingMoreMemories,
              hasMoreMemories,
              let sessionUserID = currentUserIDProvider(),
              let userID = profile?.id,
              userID == (targetUserID ?? sessionUserID) else { return }

        let version = loadVersion
        let nextLimit = memoriesLimit + Self.memoriesPageSize
        isLoadingMoreMemories = true
        loadMoreMemoriesErrorMessage = nil
        defer { if version == loadVersion { isLoadingMoreMemories = false } }

        do {
            let fetchedCaprices = try await getCapricesUseCase.execute(userID: userID, limit: nextLimit + 1)
            try Task.checkCancellation()
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }

            memoriesLimit = nextLimit
            hasMoreMemories = fetchedCaprices.count > nextLimit
            let pageCaprices = Array(fetchedCaprices.prefix(nextLimit))
            caprices = isOwnProfile
                ? pageCaprices
                : pageCaprices.filter { $0.isVisibleInFriendsFeed(to: sessionUserID) }
        } catch is CancellationError {
            return
        } catch {
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }
            loadMoreMemoriesErrorMessage = "No se pudieron cargar más recuerdos. Inténtalo de nuevo."
            let nsError = error as NSError
            print("[ProfileMemories] load more \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
        }
    }

    func loadStatistics(at date: Date, forceRefresh: Bool = false) async {
        guard !isLoadingMemories, memoriesErrorMessage == nil || !caprices.isEmpty,
              let sessionUserID = currentUserIDProvider(), let profileID = profile?.id,
              profileID == (targetUserID ?? sessionUserID) else { return }
        let snapshot = caprices
        let now = Int64(date.timeIntervalSince1970 * 1_000)
        let closedIDs = snapshot.filter { $0.expirationTimestamp <= now }.map(\.id)
        if !forceRefresh {
            if isLoadingStatistics, loadingStatisticsIDs == closedIDs { return }
            if loadedStatisticsIDs == closedIDs, decisionStatistics != nil { return }
        }
        statisticsVersion += 1
        let version = statisticsVersion
        if loadedStatisticsIDs != closedIDs { decisionStatistics = nil }
        isLoadingStatistics = true
        loadingStatisticsIDs = closedIDs
        statisticsErrorMessage = nil
        defer {
            if version == statisticsVersion {
                isLoadingStatistics = false
                loadingStatisticsIDs = nil
            }
        }
        do {
            let statistics = try await getStatisticsUseCase.execute(caprices: snapshot, now: now)
            guard !Task.isCancelled, version == statisticsVersion,
                  currentUserIDProvider() == sessionUserID, profile?.id == profileID,
                  caprices == snapshot else { return }
            decisionStatistics = statistics
            loadedStatisticsIDs = closedIDs
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, version == statisticsVersion,
                  currentUserIDProvider() == sessionUserID, profile?.id == profileID else { return }
            statisticsErrorMessage = "No se pudieron cargar los resultados. Inténtalo de nuevo."
            let error = error as NSError
            print("[ProfileStatistics] \(error.domain) (\(error.code)): \(error.localizedDescription)")
        }
    }

    func clearBiographyError() {
        biographyErrorMessage = nil
    }

    @discardableResult
    func saveBiography(_ biography: String) async -> Bool {
        guard !isSavingBiography, !isSavingProfilePhoto else { return false }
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
                bio: biography,
                photoURL: currentProfile.photoURL,
                locationCell: currentProfile.locationCell
            )
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard !Task.isCancelled, currentUserIDProvider() == userID,
                  profile?.id == userID else { return false }
            switch error {
            case UpdateUserBiographyError.biographyTooLong:
                biographyErrorMessage = "La biografía no puede superar los \(UpdateUserBiographyUseCase.maxLength) caracteres."
            default:
                biographyErrorMessage = "No se pudo guardar la biografía. Inténtalo de nuevo."
            }
            let error = error as NSError
            print("[ProfileBiography] \(error.domain) (\(error.code)): \(error.localizedDescription)")
            return false
        }
    }

    func clearProfilePhotoError() {
        profilePhotoErrorMessage = nil
    }

    @discardableResult
    func saveProfilePhoto(_ imageData: Data?) async -> Bool {
        guard !isSavingBiography, !isSavingProfilePhoto else { return false }
        guard isOwnProfile, let userID = currentUserIDProvider(),
              let currentProfile = profile, currentProfile.id == userID else {
            profilePhotoErrorMessage = "Solo puedes editar la foto de tu perfil."
            return false
        }

        profilePhotoVersion += 1
        let version = profilePhotoVersion
        isSavingProfilePhoto = true
        profilePhotoErrorMessage = nil
        defer { isSavingProfilePhoto = false }

        do {
            let photoURL = try await updateUserPhotoUseCase.execute(userID: userID, imageData: imageData)
            guard !Task.isCancelled, version == profilePhotoVersion,
                  currentUserIDProvider() == userID, isOwnProfile,
                  profile?.id == userID else { return false }
            profile = UserProfile(
                id: currentProfile.id,
                username: currentProfile.username,
                createdAt: currentProfile.createdAt,
                bio: currentProfile.bio,
                photoURL: photoURL,
                locationCell: currentProfile.locationCell
            )
            return true
        } catch is CancellationError {
            return false
        } catch {
            guard !Task.isCancelled, version == profilePhotoVersion,
                  currentUserIDProvider() == userID, profile?.id == userID else { return false }
            profilePhotoErrorMessage = "No se pudo guardar la foto. Inténtalo de nuevo."
            let error = error as NSError
            print("[ProfilePhoto] \(error.domain) (\(error.code)): \(error.localizedDescription)")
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
        let profilePhotoVersionAtStart = profilePhotoVersion
        defer {
            if version == loadVersion {
                isLoading = false
            }
        }

        guard !isSavingBiography, !isSavingProfilePhoto else { return }
        do {
            let loadedProfile = try await getUserProfileUseCase.execute(userID: userID)
            try Task.checkCancellation()
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }
            guard biographyVersionAtStart == biographyVersion,
                  profilePhotoVersionAtStart == profilePhotoVersion else { return }
            profile = loadedProfile
        } catch is CancellationError {
            // Salir de la pestaña cancela la carga sin mostrar un error.
        } catch {
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version),
                  biographyVersionAtStart == biographyVersion,
                  profilePhotoVersionAtStart == profilePhotoVersion else { return }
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
            let requestedLimit = Self.memoriesPageSize
            let fetchedCaprices = try await getCapricesUseCase.execute(userID: userID, limit: requestedLimit + 1)
            try Task.checkCancellation()
            guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }
            memoriesLimit = requestedLimit
            hasMoreMemories = fetchedCaprices.count > requestedLimit
            let loadedCaprices = Array(fetchedCaprices.prefix(requestedLimit))
            caprices = isOwnProfile
                ? loadedCaprices
                : loadedCaprices.filter {
                    $0.isVisibleInFriendsFeed(to: sessionUserID)
                }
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
