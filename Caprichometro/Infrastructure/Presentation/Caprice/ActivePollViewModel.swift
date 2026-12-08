import Foundation
import Observation

@MainActor
@Observable
final class ActivePollViewModel {
    private(set) var userVote: Vote?
    private(set) var pendingVoteOption: Int?
    private(set) var isCorrectingVote = false
    private(set) var isLoadingVote = false
    private(set) var isCastingVote = false
    private(set) var hasLoadedVote = false
    private(set) var errorMessage: String?
    private(set) var votes: [Vote] = []
    private(set) var hasLoadedVotes = false
    private(set) var isLoadingVotes = false
    private(set) var isObservingVotes = false
    private(set) var votesErrorMessage: String?
    private(set) var finalDecision: Int?
    private(set) var finalDecisionAt: Int64?
    private(set) var isSavingFinalDecision = false
    private(set) var finalDecisionErrorMessage: String?
    private(set) var isUpdatingCaprice = false
    private(set) var isDeletingCaprice = false
    private(set) var capriceMutationErrorMessage: String?
    private(set) var caprice: Caprice
    private let calculateVerdictUseCase = CalculateVerdictUseCase()
    private let repository: any VoteRepository
    private let castVoteUseCase: CastVoteUseCase
    private let observeVotesUseCase: ObserveVotesUseCase
    private let updateCapriceUseCase: UpdateCapriceUseCase?
    private let deleteCapriceUseCase: DeleteCapriceUseCase?
    private let getCapriceDetailsUseCase: GetCapriceDetailsUseCase?
    private let confirmFinalDecisionUseCase: ConfirmFinalDecisionUseCase?
    private let currentUserIDProvider: @MainActor () -> String?
    // pollState depende de este UID: sus cambios deben actualizar la vista.
    private var loadedUserID: String?
    @ObservationIgnored private var loadVersion = 0
    @ObservationIgnored private var observationVersion = 0
    @ObservationIgnored private var observedUserID: String?
    @ObservationIgnored private var observationTask: Task<Void, Never>?
    @ObservationIgnored private var pendingVoteAllowsChange = false

    init(
        caprice: Caprice,
        repository: any VoteRepository,
        castVoteUseCase: CastVoteUseCase,
        observeVotesUseCase: ObserveVotesUseCase,
        updateCapriceUseCase: UpdateCapriceUseCase? = nil,
        deleteCapriceUseCase: DeleteCapriceUseCase? = nil,
        getCapriceDetailsUseCase: GetCapriceDetailsUseCase? = nil,
        confirmFinalDecisionUseCase: ConfirmFinalDecisionUseCase? = nil,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.caprice = caprice
        self.repository = repository
        self.castVoteUseCase = castVoteUseCase
        self.observeVotesUseCase = observeVotesUseCase
        self.updateCapriceUseCase = updateCapriceUseCase
        self.deleteCapriceUseCase = deleteCapriceUseCase
        self.getCapriceDetailsUseCase = getCapriceDetailsUseCase
        self.confirmFinalDecisionUseCase = confirmFinalDecisionUseCase
        self.currentUserIDProvider = currentUserIDProvider
        self.finalDecision = caprice.finalDecision
        self.finalDecisionAt = caprice.finalDecisionAt
    }

    var isAuthor: Bool { currentUserIDProvider() == caprice.userID }
    var currentUserID: String? { currentUserIDProvider() }
    var voteSummary: VoteSummary { VoteSummary(votes: votes) }
    var verdict: VerdictResult? {
        guard hasLoadedVotes else { return nil }
        return calculateVerdictUseCase.execute(caprice: caprice, votes: votes)
    }

    func canEditCaprice(at date: Date) -> Bool {
        guard let userID = currentUserIDProvider(),
              userID == caprice.userID,
              loadedUserID == userID else { return false }
        return Int64(date.timeIntervalSince1970 * 1_000) < caprice.expirationTimestamp
            && hasLoadedVotes
            && votes.isEmpty
            && !isUpdatingCaprice
            && !isDeletingCaprice
    }

    func updateCaprice(
        type: String,
        question: String,
        answer1: String,
        answer2: String,
        price: Double?
    ) async -> Caprice? {
        guard !isUpdatingCaprice, !isDeletingCaprice,
              let updateCapriceUseCase else { return nil }
        let ownerID = caprice.userID
        isUpdatingCaprice = true
        capriceMutationErrorMessage = nil
        defer { isUpdatingCaprice = false }

        do {
            let updated = try await updateCapriceUseCase.execute(
                caprice: caprice,
                type: type,
                question: question,
                answer1: answer1,
                answer2: answer2,
                price: price
            )
            guard currentUserIDProvider() == ownerID else { return nil }
            caprice = updated
            return updated
        } catch is CancellationError {
            return nil
        } catch {
            capriceMutationErrorMessage = mutationMessage(for: error, deleting: false)
            log(error)
            return nil
        }
    }

    func deleteCaprice() async -> Bool {
        guard !isUpdatingCaprice, !isDeletingCaprice,
              let deleteCapriceUseCase else { return false }
        let ownerID = caprice.userID
        isDeletingCaprice = true
        capriceMutationErrorMessage = nil
        defer { isDeletingCaprice = false }

        do {
            try await deleteCapriceUseCase.execute(capriceID: caprice.id, ownerID: ownerID)
            return currentUserIDProvider() == ownerID
        } catch is CancellationError {
            return false
        } catch {
            capriceMutationErrorMessage = mutationMessage(for: error, deleting: true)
            log(error)
            return false
        }
    }

    func clearCapriceMutationError() {
        capriceMutationErrorMessage = nil
    }

    private func mutationMessage(for error: Error, deleting: Bool) -> String {
        if let error = error as? UpdateCapriceUseCaseError {
            switch error {
            case .notAuthor:
                return "Solo el autor puede modificar esta publicación."
            case .pollClosed:
                return "Ya no puedes editar un capricho cerrado."
            case .hasVotes:
                return "No puedes editar un capricho que ya recibió votos."
            }
        }

        if let error = error as? DeleteCapriceUseCaseError {
            switch error {
            case .notAuthor:
                return "Solo el autor puede modificar esta publicación."
            case .missingCapriceID:
                return "No se encontró este capricho."
            }
        }

        if let error = error as? CapriceRepositoryError, case .capriceNotFound = error {
            return "No se encontró este capricho."
        }

        if let error = error as? CapriceValidationError {
            switch error {
            case .questionRequired:
                return "Escribe una pregunta."
            case .questionTooShort:
                return "La pregunta debe tener al menos 6 caracteres."
            case .questionTooLong:
                return "La pregunta no puede superar 200 caracteres."
            case .firstAnswerRequired, .secondAnswerRequired:
                return "Escribe las dos opciones."
            case .firstAnswerTooLong, .secondAnswerTooLong:
                return "Cada opción puede tener hasta 60 caracteres."
            case .duplicateAnswers:
                return "Las dos opciones deben ser diferentes."
            case .invalidPrice:
                return "Escribe un precio válido entre 0 y 1.000.000 €."
            }
        }

        return deleting
            ? "No se pudo eliminar el capricho. Inténtalo otra vez."
            : "No se pudo modificar el capricho. Inténtalo otra vez."
    }

    func refreshFinalDecision() async {
        guard let userID = currentUserIDProvider(),
              !userID.isEmpty,
              caprice.isVisible(to: userID),
              let getCapriceDetailsUseCase else { return }

        do {
            guard let latestCaprice = try await getCapriceDetailsUseCase.execute(capriceID: caprice.id),
                  !Task.isCancelled,
                  currentUserIDProvider() == userID,
                  latestCaprice.id == caprice.id,
                  latestCaprice.userID == caprice.userID,
                  latestCaprice.isVisible(to: userID) else { return }

            let decision = latestCaprice.finalDecision.flatMap { (1...2).contains($0) ? $0 : nil }
            finalDecision = decision
            finalDecisionAt = decision == nil ? nil : latestCaprice.finalDecisionAt
        } catch is CancellationError {
            return
        } catch {
            log(error)
        }
    }

    func pollState(at date: Date) -> PollState? {
        guard let userID = currentUserIDProvider(), !userID.isEmpty else { return nil }
        guard caprice.isVisible(to: userID) else { return nil }
        let remaining = max(0, caprice.expirationTimestamp - Int64(date.timeIntervalSince1970 * 1_000))
        let summary = loadedUserID == userID && hasLoadedVotes ? voteSummary : nil
        if remaining == 0 {
            return .expired(verdict: summary == nil ? nil : verdict)
        }
        if userID == caprice.userID {
            return .author(remainingMillis: remaining, summary: summary)
        }
        guard loadedUserID == userID, hasLoadedVote else { return nil }
        if let userVote {
            return .voted(selectedOption: userVote.option, remainingMillis: remaining, summary: summary)
        }
        return .active(remainingMillis: remaining)
    }

    func canShowPercentages(at date: Date) -> Bool {
        guard let userID = currentUserIDProvider(), loadedUserID == userID else { return false }
        return pollState(at: date)?.allowsPercentages == true
    }

    func observeVotes() async {
        observationVersion += 1
        let version = observationVersion
        let previousTask = observationTask
        previousTask?.cancel()
        await previousTask?.value
        guard !Task.isCancelled, version == observationVersion,
              let userID = currentUserIDProvider(), !userID.isEmpty else { return }
        if observedUserID != userID {
            votes = []
            hasLoadedVotes = false
        }
        observedUserID = userID
        isObservingVotes = true
        isLoadingVotes = !hasLoadedVotes
        votesErrorMessage = nil
        let useCase = observeVotesUseCase
        let capriceID = caprice.id
        let task = Task { @MainActor [weak self] in
            defer {
                if self?.observationVersion == version {
                    self?.isLoadingVotes = false
                    self?.isObservingVotes = false
                    self?.observationTask = nil
                }
            }
            do {
                for try await updates in try useCase.execute(capriceID: capriceID) {
                    try Task.checkCancellation()
                    guard let self, self.observationVersion == version else { continue }
                    guard self.currentUserIDProvider() == userID else {
                        self.suspendVoteObservation(clearResults: true)
                        continue // La siguiente espera propaga la cancelación al listener.
                    }
                    self.votes = updates.filter { $0.capriceID == capriceID && ($0.option == 1 || $0.option == 2) }
                    if let myVote = self.votes.first(where: { $0.voterID == userID }) {
                        self.userVote = myVote
                        if self.pendingVoteOption == myVote.option {
                            self.pendingVoteOption = nil
                            self.pendingVoteAllowsChange = false
                            self.isCorrectingVote = false
                            self.errorMessage = nil
                        }
                    }
                    if !self.hasLoadedVote { self.errorMessage = nil }
                    self.loadedUserID = userID
                    self.hasLoadedVote = true
                    self.isLoadingVote = false
                    self.hasLoadedVotes = true
                    self.isLoadingVotes = false
                    self.votesErrorMessage = nil
                }
            } catch is CancellationError {
                // Salir o pasar a segundo plano cancela la escucha sin error.
            } catch {
                guard let self, !Task.isCancelled, self.observationVersion == version,
                      self.currentUserIDProvider() == userID else { return }
                self.votesErrorMessage = "No se pudieron actualizar los votos. Inténtalo de nuevo."
                self.log(error)
            }
        }
        observationTask = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    func suspendVoteObservation(clearResults: Bool = false) {
        observationVersion += 1
        observationTask?.cancel()
        isObservingVotes = false
        isLoadingVotes = false
        if clearResults {
            votes = []
            hasLoadedVotes = false
            votesErrorMessage = nil
            observedUserID = nil
        }
    }

    deinit { observationTask?.cancel() }

    func canVote(at date: Date) -> Bool {
        guard !isLoadingVote, !isCastingVote, let state = pollState(at: date) else { return false }
        if case .active = state { return true }
        if case .voted = state { return isCorrectingVote }
        return false
    }

    func beginVoteCorrection(at date: Date = Date()) {
        guard !isAuthor, userVote != nil, !isLoadingVote, !isCastingVote,
              case .voted = pollState(at: date) else { return }
        isCorrectingVote = true
        pendingVoteOption = nil
        pendingVoteAllowsChange = false
        errorMessage = nil
    }

    func cancelVoteCorrection() {
        guard !isCastingVote else { return }
        isCorrectingVote = false
        pendingVoteOption = nil
        pendingVoteAllowsChange = false
        errorMessage = nil
    }

    func loadVote() async {
        guard !isCastingVote else { return }
        loadVersion += 1
        let version = loadVersion
        userVote = nil
        pendingVoteOption = nil
        pendingVoteAllowsChange = false
        isCorrectingVote = false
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
            if userVote == nil { userVote = vote }
            if vote != nil { pendingVoteOption = nil }
            loadedUserID = userID
            hasLoadedVote = true
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, version == loadVersion, currentUserIDProvider() == userID else { return }
            if !hasLoadedVote || loadedUserID != userID {
                errorMessage = "No se pudo comprobar tu voto. Inténtalo de nuevo."
                log(error)
            }
        }
    }

    func castVote(option: Int, at date: Date = Date()) async {
        guard canVote(at: date), let userID = currentUserIDProvider() else { return }
        let allowChange = isCorrectingVote
        isCastingVote = true
        pendingVoteOption = option
        pendingVoteAllowsChange = allowChange
        errorMessage = nil
        defer { isCastingVote = false }
        do {
            let vote = try await castVoteUseCase.execute(
                caprice: caprice,
                voterID: userID,
                option: option,
                allowChange: allowChange
            )
            guard !Task.isCancelled, currentUserIDProvider() == userID, loadedUserID == userID else { return }
            userVote = vote
            pendingVoteOption = nil
            pendingVoteAllowsChange = false
            isCorrectingVote = false
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, currentUserIDProvider() == userID else { return }
            // La escucha puede confirmar el voto mientras se guarda; si falla, se conserva el modo para reintentar.
            if userVote?.option == option {
                pendingVoteOption = nil
                pendingVoteAllowsChange = false
                isCorrectingVote = false
                errorMessage = nil
            } else if pollHasClosed(at: Date()) || isPollClosedError(error) {
                pendingVoteOption = nil
                pendingVoteAllowsChange = false
                isCorrectingVote = false
                errorMessage = pollClosureMessage(isCorrection: allowChange)
                log(error)
            } else {
                pendingVoteOption = option
                pendingVoteAllowsChange = allowChange
                errorMessage = message(for: error)
                log(error)
            }
        }
    }

    func expirePendingVoteIfNeeded(at date: Date = Date()) {
        guard pollHasClosed(at: date) else { return }

        let pendingOption = pendingVoteOption
        let wasCorrection = pendingVoteAllowsChange || isCorrectingVote
        guard pendingOption != nil || isCorrectingVote else { return }

        pendingVoteOption = nil
        pendingVoteAllowsChange = false
        isCorrectingVote = false

        if let pendingOption, userVote?.option == pendingOption {
            errorMessage = nil
        } else {
            errorMessage = pollClosureMessage(isCorrection: wasCorrection)
        }
    }

    func retryPendingVote(at date: Date = Date()) async {
        guard let option = pendingVoteOption else { return }
        guard !pollHasClosed(at: date) else {
            expirePendingVoteIfNeeded(at: date)
            return
        }
        if pendingVoteAllowsChange {
            guard case .voted = pollState(at: date) else { return }
            isCorrectingVote = true
        }
        guard canVote(at: date) else { return }
        await castVote(option: option, at: date)
    }

    private func pollHasClosed(at date: Date) -> Bool {
        Int64(date.timeIntervalSince1970 * 1_000) >= caprice.expirationTimestamp
    }

    private func isPollClosedError(_ error: Error) -> Bool {
        guard let voteError = error as? CastVoteError else { return false }
        if case .pollClosed = voteError { return true }
        return false
    }

    private func pollClosureMessage(isCorrection: Bool) -> String {
        isCorrection
            ? "La votación cerró antes de guardar tu cambio."
            : "La votación cerró antes de poder enviar tu voto pendiente."
    }

    func confirmFinalDecision(option: Int) async {
        guard !isSavingFinalDecision, finalDecision != option else { return }
        guard let userID = currentUserIDProvider(), !userID.isEmpty else {
            finalDecisionErrorMessage = "Inicia sesión para guardar tu decisión."
            return
        }
        guard let confirmFinalDecisionUseCase else {
            finalDecisionErrorMessage = "No se pudo guardar la decisión. Inténtalo de nuevo."
            return
        }

        isSavingFinalDecision = true
        finalDecisionErrorMessage = nil
        defer { isSavingFinalDecision = false }

        do {
            let decidedAt = try await confirmFinalDecisionUseCase.execute(
                caprice: caprice,
                authorID: userID,
                option: option,
                totalVotes: voteSummary.totalCount
            )
            guard !Task.isCancelled, currentUserIDProvider() == userID else { return }
            finalDecision = option
            finalDecisionAt = decidedAt
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, currentUserIDProvider() == userID else { return }
            if let decisionError = error as? ConfirmFinalDecisionError {
                switch decisionError {
                case .notAuthor:
                    finalDecisionErrorMessage = "Solo el autor puede guardar esta decisión."
                case .invalidCaprice:
                    finalDecisionErrorMessage = "Este capricho ya no está disponible."
                case .invalidOption:
                    finalDecisionErrorMessage = "Selecciona una de las dos opciones."
                case .pollStillOpen:
                    finalDecisionErrorMessage = "Espera a que se cierre la votación."
                case .noVotes:
                    finalDecisionErrorMessage = "Necesitas al menos un voto para decidir."
                }
            } else {
                finalDecisionErrorMessage = "No se pudo guardar la decisión. Inténtalo de nuevo."
            }
            let error = error as NSError
            print("[FinalDecision] \(error.domain) (\(error.code)): \(error.localizedDescription)")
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
        case .capriceNotVisible: return "Este capricho no está disponible para ti."
        case .voteNotFound: return "No se encontró tu voto para rectificarlo. Actualiza e inténtalo de nuevo."
        }
    }

    private func log(_ error: Error) {
        let error = error as NSError
        print("[Voting] \(error.domain) (\(error.code)): \(error.localizedDescription)")
    }
}
