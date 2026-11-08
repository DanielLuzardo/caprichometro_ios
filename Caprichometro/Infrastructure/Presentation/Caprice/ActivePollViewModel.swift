import Foundation
import Observation

@MainActor
@Observable
final class ActivePollViewModel {
    private(set) var userVote: Vote?
    private(set) var isLoadingVote = false
    private(set) var isCastingVote = false
    private(set) var hasLoadedVote = false
    private(set) var errorMessage: String?
    private let caprice: Caprice
    private let repository: any VoteRepository
    private let castVoteUseCase: CastVoteUseCase
    private let currentUserIDProvider: @MainActor () -> String?
    @ObservationIgnored private var loadedUserID: String?
    @ObservationIgnored private var loadVersion = 0

    init(
        caprice: Caprice,
        repository: any VoteRepository,
        castVoteUseCase: CastVoteUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.caprice = caprice
        self.repository = repository
        self.castVoteUseCase = castVoteUseCase
        self.currentUserIDProvider = currentUserIDProvider
    }

    var isAuthor: Bool { currentUserIDProvider() == caprice.userID }

    func canVote(at date: Date) -> Bool {
        guard let userID = currentUserIDProvider(), !userID.isEmpty else { return false }
        return loadedUserID == userID && hasLoadedVote && userVote == nil
            && !isLoadingVote && !isCastingVote && userID != caprice.userID
            && Int64(date.timeIntervalSince1970 * 1_000) < caprice.expirationTimestamp
    }

    func loadVote() async {
        guard !isCastingVote else { return }
        loadVersion += 1
        let version = loadVersion
        userVote = nil
        hasLoadedVote = false
        loadedUserID = nil
        isLoadingVote = false
        errorMessage = nil
        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            errorMessage = "Inicia sesión para votar."
            return
        }
        if userID == caprice.userID {
            loadedUserID = userID
            hasLoadedVote = true
            return
        }
        isLoadingVote = true
        defer { if version == loadVersion { isLoadingVote = false } }
        do {
            let vote = try await repository.getUserVote(capriceID: caprice.id, voterID: userID)
            guard !Task.isCancelled, version == loadVersion, currentUserIDProvider() == userID else { return }
            userVote = vote
            loadedUserID = userID
            hasLoadedVote = true
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, version == loadVersion, currentUserIDProvider() == userID else { return }
            errorMessage = "No se pudo comprobar tu voto. Inténtalo de nuevo."
            log(error)
        }
    }

    func castVote(option: Int, at date: Date = Date()) async {
        guard canVote(at: date), let userID = currentUserIDProvider() else { return }
        isCastingVote = true
        errorMessage = nil
        defer { isCastingVote = false }
        do {
            let vote = try await castVoteUseCase.execute(caprice: caprice, voterID: userID, option: option)
            guard !Task.isCancelled, currentUserIDProvider() == userID, loadedUserID == userID else { return }
            userVote = vote
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, currentUserIDProvider() == userID else { return }
            errorMessage = message(for: error)
            log(error)
        }
    }

    private func message(for error: Error) -> String {
        guard let error = error as? CastVoteError else { return "No se pudo guardar tu voto. Inténtalo de nuevo." }
        switch error {
        case .missingUserID: return "Inicia sesión de nuevo para votar."
        case .invalidCaprice: return "Este capricho ya no está disponible."
        case .invalidOption: return "Selecciona una de las dos opciones."
        case .ownCaprice: return "Tus amigos son quienes votan en tu capricho."
        case .pollClosed: return "La votación ya ha cerrado."
        case .notFriends: return "Solo puedes votar en los caprichos de tus amigos."
        case .userBlocked: return "No se puede votar entre usuarios bloqueados."
        case .invalidVoteData: return "No se pudo leer tu voto guardado. Inténtalo de nuevo."
        }
    }

    private func log(_ error: Error) {
        let error = error as NSError
        print("[Voting] \(error.domain) (\(error.code)): \(error.localizedDescription)")
    }
}
