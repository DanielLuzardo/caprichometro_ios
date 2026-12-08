import Foundation
import Observation

private struct ProfileStatisticsLoadOutcome: Sendable {
    let capriceID: String
    let statistics: ProfileCapriceStatistics?
    let errorMessage: String?
}

@MainActor
@Observable
final class ProfileViewModel {
    private static let memoriesPageSize = 18
    private static let statisticsConcurrencyLimit = 4

    private struct CachedVerdict {
        let finalDecision: Int
        let result: VerdictResult
    }

    private(set) var profile: UserProfile?
    private(set) var caprices: [Caprice] = []
    private(set) var totalCapriceCount: Int?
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
    @ObservationIgnored private var capriceCountVersion = 0
    @ObservationIgnored private var biographyVersion = 0
    @ObservationIgnored private var profilePhotoVersion = 0
    @ObservationIgnored private var statisticsVersion = 0
    @ObservationIgnored private var loadingStatisticsIDs: [String]?
    @ObservationIgnored private var memoriesLimit = ProfileViewModel.memoriesPageSize
    @ObservationIgnored private var cachedStatisticsProfileID: String?
    @ObservationIgnored private var verdictCache: [String: CachedVerdict] = [:]
    @ObservationIgnored private var voteCountCache: [String: Int] = [:]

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
            totalCapriceCount = nil
            caprices = []
            decisionStatistics = nil
            cachedStatisticsProfileID = nil
            verdictCache.removeAll()
            voteCountCache.removeAll()
            isLoading = false
            isLoadingMemories = false
            errorMessage = "Inicia sesión para ver tu perfil."
            return
        }

        let userID = targetUserID ?? sessionUserID
        guard !userID.isEmpty else {
            profile = nil
            totalCapriceCount = nil
            caprices = []
            decisionStatistics = nil
            isLoading = false
            isLoadingMemories = false
            errorMessage = "No se encontró este perfil."
            return
        }

        let statisticsCacheKey = "\(sessionUserID):\(userID)"
        if cachedStatisticsProfileID != statisticsCacheKey {
            cachedStatisticsProfileID = statisticsCacheKey
            totalCapriceCount = nil
            verdictCache.removeAll()
            voteCountCache.removeAll()
            decisionStatistics = nil
        }

        if profile?.id != userID {
            profile = nil
            totalCapriceCount = nil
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
        async let countLoad: Void = loadCapriceCount(userID: userID, sessionUserID: sessionUserID, version: version)
        _ = await (profileLoad, memoriesLoad)
        guard isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version),
              profile?.id == userID else { return }
        await loadStatistics(at: Date())
        await countLoad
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

    func updateCapriceLocally(_ caprice: Caprice) {
        guard isOwnProfile, profile?.id == caprice.userID,
              let index = caprices.firstIndex(where: { $0.id == caprice.id }) else { return }
        caprices[index] = caprice
    }

    func removeCapriceLocally(_ capriceID: String, ownerID: String) {
        guard isOwnProfile, profile?.id == ownerID,
              caprices.contains(where: { $0.id == capriceID }) else { return }
        caprices.removeAll { $0.id == capriceID }
        if let totalCapriceCount {
            self.totalCapriceCount = max(0, totalCapriceCount - 1)
        }
        let version = loadVersion
        statisticsVersion += 1
        verdictCache.removeValue(forKey: capriceID)
        voteCountCache.removeValue(forKey: capriceID)
        loadingStatisticsIDs = nil
        decisionStatistics = nil
        statisticsErrorMessage = nil
        Task {
            async let countLoad: Void = loadCapriceCount(userID: ownerID, sessionUserID: ownerID, version: version)
            await loadStatistics(at: Date(), forceRefresh: true)
            await countLoad
        }
    }

    func loadStatistics(at date: Date, forceRefresh: Bool = false) async {
        guard !isLoadingMemories, memoriesErrorMessage == nil || !caprices.isEmpty,
              let sessionUserID = currentUserIDProvider(), let profileID = profile?.id,
              profileID == (targetUserID ?? sessionUserID) else { return }
        let statisticsCacheKey = "\(sessionUserID):\(profileID)"
        if cachedStatisticsProfileID != statisticsCacheKey {
            cachedStatisticsProfileID = statisticsCacheKey
            verdictCache.removeAll()
            voteCountCache.removeAll()
            decisionStatistics = nil
        }
        let snapshot = caprices
        let now = Int64(date.timeIntervalSince1970 * 1_000)
        let closedCaprices = snapshot.filter { $0.expirationTimestamp <= now }
        let closedIDs = closedCaprices.map(\.id)
        if !forceRefresh, isLoadingStatistics, loadingStatisticsIDs == closedIDs { return }

        decisionStatistics = makeDecisionStatistics(caprices: closedCaprices)
        let pendingCaprices = closedCaprices.filter { caprice in
            voteCountCache[caprice.id] == nil
                || (caprice.finalDecision != nil
                    && verdictCache[caprice.id]?.finalDecision != caprice.finalDecision)
        }
        guard !pendingCaprices.isEmpty else {
            statisticsVersion += 1
            isLoadingStatistics = false
            loadingStatisticsIDs = nil
            statisticsErrorMessage = nil
            return
        }

        statisticsVersion += 1
        let version = statisticsVersion
        isLoadingStatistics = true
        loadingStatisticsIDs = closedIDs
        statisticsErrorMessage = nil
        defer {
            if version == statisticsVersion {
                isLoadingStatistics = false
                loadingStatisticsIDs = nil
            }
        }
        var failures: [String] = []
        for start in stride(from: 0, to: pendingCaprices.count, by: Self.statisticsConcurrencyLimit) {
            let end = min(start + Self.statisticsConcurrencyLimit, pendingCaprices.count)
            let batch = Array(pendingCaprices[start..<end])
            let useCase = getStatisticsUseCase
            let outcomes = await withTaskGroup(of: ProfileStatisticsLoadOutcome.self) { group in
                for caprice in batch {
                    group.addTask { @MainActor in
                        do {
                            let statistics = try await useCase.execute(caprice: caprice)
                            return ProfileStatisticsLoadOutcome(
                                capriceID: caprice.id,
                                statistics: statistics,
                                errorMessage: nil
                            )
                        } catch is CancellationError {
                            return ProfileStatisticsLoadOutcome(
                                capriceID: caprice.id,
                                statistics: nil,
                                errorMessage: nil
                            )
                        } catch {
                            return ProfileStatisticsLoadOutcome(
                                capriceID: caprice.id,
                                statistics: nil,
                                errorMessage: error.localizedDescription
                            )
                        }
                    }
                }

                var batchOutcomes: [ProfileStatisticsLoadOutcome] = []
                for await outcome in group { batchOutcomes.append(outcome) }
                return batchOutcomes
            }

            guard currentUserIDProvider() == sessionUserID, profile?.id == profileID else { return }
            for outcome in outcomes {
                guard let statistics = outcome.statistics,
                      let caprice = batch.first(where: { $0.id == outcome.capriceID }) else {
                    if let message = outcome.errorMessage { failures.append(message) }
                    continue
                }
                voteCountCache[caprice.id] = statistics.voteCount
                if let finalDecision = caprice.finalDecision {
                    verdictCache[caprice.id] = CachedVerdict(
                        finalDecision: finalDecision,
                        result: statistics.verdict
                    )
                }
            }

            guard !Task.isCancelled, version == statisticsVersion,
                  caprices == snapshot else { return }
            decisionStatistics = makeDecisionStatistics(caprices: closedCaprices)
        }

        guard !Task.isCancelled, version == statisticsVersion,
              currentUserIDProvider() == sessionUserID, profile?.id == profileID,
              caprices == snapshot else { return }
        if failures.isEmpty {
            statisticsErrorMessage = nil
        } else {
            statisticsErrorMessage = "No se pudieron cargar algunos resultados. Inténtalo de nuevo."
            print("[ProfileStatistics] Failed to load results for \(failures.count) caprices: \(failures.first ?? "unknown error")")
        }
    }

    private func makeDecisionStatistics(caprices: [Caprice]) -> ProfileDecisionStatistics {
        var verdicts: [String: VerdictResult] = [:]
        var voteCounts: [String: Int] = [:]
        for caprice in caprices {
            if let count = voteCountCache[caprice.id] {
                voteCounts[caprice.id] = count
            }
            guard let finalDecision = caprice.finalDecision,
                  let cachedVerdict = verdictCache[caprice.id],
                  cachedVerdict.finalDecision == finalDecision else { continue }
            verdicts[caprice.id] = cachedVerdict.result
        }

        let resolvedCaprices = caprices.filter {
            $0.finalDecision != nil && verdicts[$0.id] != nil
        }
        let followedDecisionCount = resolvedCaprices.count { caprice in
            guard let winningOption = verdicts[caprice.id]?.winningOption else { return false }
            return caprice.finalDecision == winningOption
        }
        return ProfileDecisionStatistics(
            resolvedCount: resolvedCaprices.count,
            followedDecisionCount: followedDecisionCount,
            verdicts: verdicts,
            voteCounts: voteCounts
        )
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

    private func loadCapriceCount(userID: String, sessionUserID: String, version: Int) async {
        guard userID == sessionUserID,
              isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }
        capriceCountVersion += 1
        let countVersion = capriceCountVersion
        do {
            let count = try await getCapricesUseCase.count(for: userID)
            guard countVersion == capriceCountVersion,
                  isCurrentLoad(userID: userID, sessionUserID: sessionUserID, version: version) else { return }
            totalCapriceCount = count
        } catch {
            // Si el servidor no responde, se conserva el último total confirmado.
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
