import Foundation
import SwiftUI
import UIKit

private enum ActivePollSheet: String, Identifiable {
    case comments
    case report
    case edit

    var id: String { rawValue }
}

struct ActivePollView: View {
    @State private var caprice: Caprice
    let authorUsername: String?
    let authorPhotoURL: String?
    let onReturnHome: (() -> Void)?
    let onOpenOwnProfile: (() -> Void)?
    let onOpenGeneralAuthorProfile: (() -> Void)?
    let onReportCaprice: (() -> Void)?
    let onCapriceUpdated: ((Caprice) -> Void)?
    let onCapriceDeleted: ((String) -> Void)?
    @State private var viewModel: ActivePollViewModel
    @State private var placeNameViewModel: ApproximatePlaceNameViewModel
    @State private var showsResult: Bool
    @State private var showsPhoto = false
    @State private var activeSheet: ActivePollSheet?
    @State private var showsDeleteConfirmation = false
    @Environment(\.dismiss) private var dismiss
    @State private var selectedAuthorID: String?
    @State private var requestedOption: Int?
    @State private var loadRetryVersion = 0
    @State private var observationRetryVersion = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(FriendRequestsViewModel.self) private var friendships: FriendRequestsViewModel?
    @Environment(NetworkConnectivityMonitor.self) private var connectivityMonitor: NetworkConnectivityMonitor?

    private let pollBackground = Color(red: 15.0 / 255, green: 15.0 / 255, blue: 15.0 / 255)
    private let pollCardBackground = Color(white: 0.08)
    private let pollLime = Color(red: 212.0 / 255, green: 1, blue: 0)
    private let pollSecondary = Color(red: 170.0 / 255, green: 170.0 / 255, blue: 170.0 / 255)

    init(
        caprice: Caprice,
        authorUsername: String? = nil,
        authorPhotoURL: String? = nil,
        viewModel: ActivePollViewModel? = nil,
        onReturnHome: (() -> Void)? = nil,
        onOpenOwnProfile: (() -> Void)? = nil,
        onOpenGeneralAuthorProfile: (() -> Void)? = nil,
        onReportCaprice: (() -> Void)? = nil,
        onCapriceUpdated: ((Caprice) -> Void)? = nil,
        onCapriceDeleted: ((String) -> Void)? = nil
    ) {
        _caprice = State(initialValue: caprice)
        self.authorUsername = authorUsername
        self.authorPhotoURL = authorPhotoURL
        self.onReturnHome = onReturnHome
        self.onOpenOwnProfile = onOpenOwnProfile
        self.onOpenGeneralAuthorProfile = onOpenGeneralAuthorProfile
        self.onReportCaprice = onReportCaprice
        self.onCapriceUpdated = onCapriceUpdated
        self.onCapriceDeleted = onCapriceDeleted
        _showsResult = State(initialValue: Int64(Date().timeIntervalSince1970 * 1_000) >= caprice.expirationTimestamp)
#if DEBUG
        if let viewModel {
            _viewModel = State(initialValue: viewModel)
        } else if AccessibilityAuditScenario.requested != nil {
            _viewModel = State(initialValue: previewPollViewModel(caprice, currentUserID: "preview-user"))
        } else {
            _viewModel = State(initialValue: CapriceComposition.makeActivePollViewModel(caprice: caprice))
        }
#else
        _viewModel = State(initialValue: viewModel ?? CapriceComposition.makeActivePollViewModel(caprice: caprice))
#endif
        _placeNameViewModel = State(initialValue: CapriceComposition.makeApproximatePlaceNameViewModel())
    }

    private struct ObservationID: Equatable {
        let userID: String?
        let canAccess: Bool
        let isInBackground: Bool
        let retryVersion: Int
    }

    private struct ClosingID: Equatable {
        let capriceID: String
        let isInBackground: Bool
    }

    private struct FinalDecisionRefreshID: Equatable {
        let capriceID: String
        let showsResult: Bool
        let canAccessVotes: Bool
    }

    private var canAccessVotes: Bool {
        guard let userID = viewModel.currentUserID,
              caprice.isVisible(to: userID) else { return false }
        return viewModel.isAuthor
            || caprice.nearbyCell?.isEmpty == false
            || friendships?.friends.contains { $0.id == caprice.userID } == true
    }

    private var canOpenAuthorProfile: Bool {
        if viewModel.isAuthor {
            return onOpenOwnProfile != nil
        }
        return friendships?.friends.contains { $0.id == caprice.userID } == true
            || (authorUsername != nil && onOpenGeneralAuthorProfile != nil)
    }

    private func openAuthorProfile() {
        if viewModel.isAuthor {
            onOpenOwnProfile?()
        } else if friendships?.friends.contains(where: { $0.id == caprice.userID }) == true {
            selectedAuthorID = caprice.userID
        } else {
            onOpenGeneralAuthorProfile?()
        }
    }

    private func handleScenePhaseChange(_ phase: ScenePhase) {
        guard phase == .active else { return }
        Task { await refreshLocationAndPendingVote() }
    }

    private func refreshLocationAndPendingVote() async {
        await placeNameViewModel.load(cellID: effectiveLocationCell)
        guard let connectivityMonitor, connectivityMonitor.isConnected else { return }
        await viewModel.retryPendingVote()
    }

    private func handleConnectivityChange(wasConnected: Bool?, isConnected: Bool?) {
        guard wasConnected == false,
              isConnected == true,
              scenePhase == .active,
              viewModel.pendingVoteOption != nil else { return }
        Task { await viewModel.retryPendingVote() }
    }

    private var observationID: ObservationID {
        ObservationID(
            userID: viewModel.currentUserID,
            canAccess: canAccessVotes,
            isInBackground: scenePhase == .background,
            retryVersion: observationRetryVersion
        )
    }

    private func activeMessage(for state: PollState?) -> String {
        switch state {
        case .author: "Tus amigos están votando."
        case .voted: "Tu voto está guardado."
        default: "Elige una opción."
        }
    }

    private var publicationDate: Date {
        Date(timeIntervalSince1970: Double(caprice.timestamp) / 1_000)
    }

    private var expirationDate: Date {
        Date(timeIntervalSince1970: Double(caprice.expirationTimestamp) / 1_000)
    }

    private var effectiveLocationCell: String? {
        let authorLocationCell = friendships?.friends.first { $0.id == caprice.userID }?.locationCell
        return caprice.effectiveDistanceCell(authorLocationCell: authorLocationCell)
    }

    private var approximatePlaceLabel: String? {
        guard effectiveLocationCell != nil else { return nil }
        if let distance = placeNameViewModel.approximateDistanceMeters {
            let distanceLabel = NearbyCellGrid.approximateDistanceLabel(distance)
            if let placeName = placeNameViewModel.placeName {
                return "\(distanceLabel) · \(placeName)"
            }
            return distanceLabel
        }
        if let placeName = placeNameViewModel.placeName {
            return "Zona aproximada · \(placeName)"
        }
        return placeNameViewModel.isLoading
            ? "Buscando zona aproximada…"
            : "Ubicación aproximada"
    }

    @ViewBuilder
    private var mainContent: some View {
        if !canAccessVotes {
            unavailableContent
        } else if showsResult {
            resultContent
        } else {
            pollContent
        }
    }

    private var resultContent: some View {
        makeResultView()
    }

    private func makeResultView() -> ResultView {
        let hasAccess: Bool = canAccessVotes
        let canOpenProfile: Bool = canOpenAuthorProfile
        let onOpenProfile: () -> Void = { openAuthorProfile() }
        let onOpenPhoto: () -> Void = { showsPhoto = true }
        let onOpenComments: () -> Void = { activeSheet = .comments }
        let onReport: (() -> Void)? = { openReportSheet() }
        let onDelete: (() -> Void)?
        if viewModel.isAuthor {
            onDelete = { requestCapriceDeletion() }
        } else {
            onDelete = nil
        }
        let onClose: () -> Void = { closeResult() }
        let onRetry: () -> Void = { observationRetryVersion += 1 }
        let locationDescription: String? = approximatePlaceLabel

        return ResultView(
            caprice: caprice,
            authorUsername: authorUsername,
            authorPhotoURL: authorPhotoURL,
            viewModel: viewModel,
            hasAccess: hasAccess,
            canOpenAuthorProfile: canOpenProfile,
            onOpenAuthorProfile: onOpenProfile,
            onOpenPhoto: onOpenPhoto,
            onOpenComments: onOpenComments,
            approximateLocationDescription: locationDescription,
            onReportCaprice: onReport,
            onDeleteCaprice: onDelete,
            onClose: onClose,
            onRetry: onRetry
        )
    }

    var body: some View {
        mainContent
        .simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .local)
                .onEnded { value in
                    let horizontal = value.translation.width
                    let vertical = value.translation.height
                    guard value.startLocation.x <= 28,
                          horizontal >= 90,
                          horizontal > abs(vertical) * 1.4 else { return }
                    dismiss()
                }
        )
        .fullScreenCover(isPresented: $showsPhoto) {
            FullScreenImageViewer(capriceID: caprice.id, imageURL: caprice.imageURL)
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .comments:
                FeedCommentsPreviewSheet(caprice: caprice, authorUsername: authorUsername ?? "Tú")
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            case .report:
                CapriceReportSheet(
                    caprice: caprice,
                    authorUsername: authorUsername ?? "usuario",
                    reporterUserID: viewModel.currentUserID ?? "",
                    onSubmit: submitReport,
                    onReported: {},
                    onBlockAuthor: {
                        guard let friendships else { return false }
                        return await friendships.blockUser(userID: caprice.userID)
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            case .edit:
                EditCapriceSheet(
                    caprice: caprice,
                    isSaving: viewModel.isUpdatingCaprice,
                    errorMessage: viewModel.capriceMutationErrorMessage,
                    onSave: saveCapriceEdits
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .confirmationDialog(
            "¿Eliminar capricho?",
            isPresented: $showsDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Eliminar capricho", role: .destructive) {
                Task { await deleteCaprice() }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se eliminarán también sus votos, foto y comentarios. Esta acción no se puede deshacer.")
        }
        .alert(
            "No se pudo completar la acción",
            isPresented: Binding(
                get: { viewModel.capriceMutationErrorMessage != nil && activeSheet != .edit },
                set: { if !$0 { viewModel.clearCapriceMutationError() } }
            )
        ) {
            Button("Entendido", role: .cancel) { viewModel.clearCapriceMutationError() }
        } message: {
            Text(AppLanguage.localized(viewModel.capriceMutationErrorMessage ?? "Vuelve a intentarlo."))
        }
        .navigationTitle(showsResult ? "El veredicto" : (authorUsername == nil ? "Tu capricho" : "Capricho"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(showsResult ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            if !showsResult && canAccessVotes {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { activeSheet = .comments } label: {
                        Image(systemName: "bubble.left")
                    }
                    .accessibilityLabel("Ver comentarios")
                }
                if viewModel.isAuthor {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if viewModel.canEditCaprice(at: Date()) {
                                Button {
                                    viewModel.clearCapriceMutationError()
                                    activeSheet = .edit
                                } label: {
                                    Label("Editar capricho", systemImage: "pencil")
                                }
                            }
                            Button(role: .destructive, action: requestCapriceDeletion) {
                                Label("Eliminar capricho", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel("Opciones del capricho")
                        .disabled(viewModel.isUpdatingCaprice || viewModel.isDeletingCaprice)
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button(role: .destructive, action: openReportSheet) {
                                Label("Denunciar publicación", systemImage: "flag")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel("Más opciones de la publicación")
                    }
                }
            }
        }
        .navigationDestination(item: $selectedAuthorID) { userID in
            FriendProfileView(userID: userID).id(userID)
        }
        .onChange(of: friendships?.friends.map { $0.id } ?? []) { _, friendIDs in
            if let selectedAuthorID, !friendIDs.contains(selectedAuthorID) { self.selectedAuthorID = nil }
        }
        .task(id: loadRetryVersion) {
            if !showsResult, canAccessVotes { await viewModel.loadVote() }
        }
        .task(id: ClosingID(capriceID: caprice.id, isInBackground: scenePhase == .background)) {
            await showResultWhenClosed()
        }
        .task(id: FinalDecisionRefreshID(
            capriceID: caprice.id,
            showsResult: showsResult,
            canAccessVotes: canAccessVotes
        )) {
            guard showsResult, canAccessVotes else { return }
            await viewModel.refreshFinalDecision()
        }
        .task(id: observationID) {
            let context = observationID
            guard context.canAccess, !context.isInBackground, context.userID != nil else {
                viewModel.suspendVoteObservation(clearResults: !context.canAccess || context.userID == nil)
                return
            }
            await viewModel.observeVotes()
        }
        .task(id: effectiveLocationCell) {
            await placeNameViewModel.load(cellID: effectiveLocationCell)
        }
        .onChange(of: scenePhase) { _, phase in
            handleScenePhaseChange(phase)
        }
        .onChange(of: connectivityMonitor?.isConnected) { wasConnected, isConnected in
            handleConnectivityChange(wasConnected: wasConnected, isConnected: isConnected)
        }
        .task(id: requestedOption) {
            guard let requestedOption else { return }
            defer { self.requestedOption = nil }
            await viewModel.castVote(option: requestedOption)
        }
        .overlay {
            if viewModel.isDeletingCaprice {
                ProgressView("Eliminando capricho…")
                    .tint(pollLime)
                    .padding(20)
                    .background(pollCardBackground, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private func openReportSheet() {
        guard !viewModel.isAuthor, canAccessVotes else { return }
        if let onReportCaprice {
            onReportCaprice()
        } else {
            activeSheet = .report
        }
    }

    private func requestCapriceDeletion() {
        guard viewModel.isAuthor, !viewModel.isDeletingCaprice else { return }
        showsDeleteConfirmation = true
    }

    private func deleteCaprice() async {
        guard await viewModel.deleteCaprice() else { return }
        onCapriceDeleted?(caprice.id)
        if let onReturnHome {
            onReturnHome()
        } else {
            dismiss()
        }
    }

    private func saveCapriceEdits(
        type: String,
        question: String,
        answer1: String,
        answer2: String,
        price: Double?
    ) async -> Bool {
        guard let updated = await viewModel.updateCaprice(
            type: type,
            question: question,
            answer1: answer1,
            answer2: answer2,
            price: price
        ) else { return false }
        caprice = updated
        onCapriceUpdated?(updated)
        return true
    }

    @MainActor
    private func submitReport(
        _ caprice: Caprice,
        _ reason: CapriceReportReason,
        _ details: String
    ) async -> Bool {
        guard let reporterUserID = viewModel.currentUserID else { return false }
        do {
            try await CapriceComposition.makeReportCapriceUseCase().execute(
                capriceID: caprice.id,
                capriceOwnerUserID: caprice.userID,
                reporterUserID: reporterUserID,
                reason: reason,
                details: details
            )
            return viewModel.currentUserID == reporterUserID
        } catch {
            let nsError = error as NSError
            print("[CapriceReport] \(nsError.domain) (\(nsError.code)): \(nsError.localizedDescription)")
            return false
        }
    }

    private var pollContent: some View {
        TimelineView(.periodic(from: publicationDate, by: 1)) { context in
            let state = viewModel.pollState(at: context.date)
            let seconds = state.map { Int((Double($0.remainingMillis) / 1_000).rounded(.up)) }
                ?? remainingSeconds(at: context.date)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    pollAuthor
                    pollQuestion

                    if caprice.hasImage {
                        Button { showsPhoto = true } label: {
                            CapriceImageView(
                                capriceID: caprice.id,
                                imageURL: caprice.imageURL,
                                contentMode: .fill
                            )
                                .frame(maxWidth: .infinity)
                                .frame(height: 260)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ampliar foto del capricho")
                    }

                    countdownCard(seconds: seconds, state: state)

                    VStack(alignment: .leading, spacing: 12) {
                        Text(viewModel.isAuthor ? "Opciones" : "¿Qué opinas?")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)

                        if viewModel.isCorrectingVote {
                            HStack(spacing: 12) {
                                Text("RECTIFICANDO TU VOTO")
                                    .font(.system(size: 12, weight: .bold))
                                    .tracking(1)
                                    .foregroundStyle(pollLime)
                                Spacer(minLength: 8)
                                Button("Cancelar") { viewModel.cancelVoteCorrection() }
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(pollSecondary)
                                    .disabled(viewModel.isCastingVote)
                            }
                            .padding(12)
                            .background(pollCardBackground, in: RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(pollLime.opacity(0.45), lineWidth: 1)
                            }
                        } else if !viewModel.isAuthor, case .some(.voted) = state {
                            Button {
                                viewModel.beginVoteCorrection(at: context.date)
                            } label: {
                                Label("Rectificar mi voto", systemImage: "arrow.uturn.backward")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(pollLime)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }

                        option(caprice.answer1, number: 1, state: state, at: context.date)
                        option(caprice.answer2, number: 2, state: state, at: context.date)

                        if viewModel.isLoadingVote {
                            ProgressView("Comprobando tu voto…")
                                .tint(pollLime)
                        } else if viewModel.isCastingVote {
                            ProgressView("Guardando voto…")
                                .tint(pollLime)
                        }

                        if let message = viewModel.errorMessage {
                            Text(AppLanguage.localized(message))
                                .font(.subheadline)
                                .foregroundStyle(.red)
                            if viewModel.pendingVoteOption != nil {
                                if connectivityMonitor?.isConnected == false {
                                    Text("Se reintentará al recuperar la conexión.")
                                        .font(.caption)
                                        .foregroundStyle(pollSecondary)
                                } else {
                                    Button("Reintentar voto") {
                                        Task { await viewModel.retryPendingVote() }
                                    }
                                    .tint(pollLime)
                                    .disabled(viewModel.isCastingVote)
                                }
                            } else if !viewModel.hasLoadedVote {
                                Button("Reintentar") { loadRetryVersion += 1 }
                                    .disabled(viewModel.isLoadingVote || viewModel.isCastingVote)
                            }
                        }
                    }

                    if canAccessVotes {
                        liveVoteStatus(state: state)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .background(pollBackground.ignoresSafeArea())
        }
    }

    private var pollAuthor: some View {
        HStack(spacing: 12) {
            Button(action: openAuthorProfile) {
                UserAvatarView(
                    userID: caprice.userID,
                    username: authorUsername ?? "Tú",
                    photoURL: authorPhotoURL ?? "",
                    size: 42
                )
                .overlay {
                    Circle().strokeBorder(pollCardBackground, lineWidth: 2)
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canOpenAuthorProfile)
            .accessibilityLabel(
                viewModel.isAuthor
                    ? "Ver mi perfil"
                    : "Ver perfil de @\(authorUsername ?? "autor")"
            )

            VStack(alignment: .leading, spacing: 4) {
                if let authorUsername {
                    Button(action: openAuthorProfile) {
                        Text("@\(authorUsername)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ver perfil de @\(authorUsername)")
                    .disabled(!canOpenAuthorProfile)
                } else {
                    Text("Tu capricho")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }

                if let approximatePlaceLabel {
                    Label(approximatePlaceLabel, systemImage: "mappin.and.ellipse")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(pollSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var pollQuestion: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(caprice.question)
                .font(.system(size: 25, weight: .bold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Text(AppLanguage.localized(caprice.type))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Color(white: 0.12), in: Capsule())

                if let price = caprice.price {
                    CapricePriceLabel(price: price)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private func countdownCard(seconds: Int, state: PollState?) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Label(
                    seconds > 0 ? "VOTACIÓN EN CURSO" : "VOTACIÓN CERRADA",
                    systemImage: seconds > 0 ? "clock" : "clock.badge.checkmark"
                )
                .font(.system(size: 11, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(seconds > 0 ? pollLime : pollSecondary)

                Text(seconds > 0
                    ? activeMessage(for: state)
                    : "Cerró el \(expirationDate.formatted(date: .abbreviated, time: .shortened)).")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(pollSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            Text(formattedTime(seconds))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .accessibilityLabel(seconds > 0 ? "Tiempo restante" : "Tiempo agotado")
                .accessibilityValue(formattedTime(seconds))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(pollCardBackground, in: RoundedRectangle(cornerRadius: 16))
    }

    private var unavailableContent: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Este capricho no está disponible para ti.")
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
        .background(Color.black.ignoresSafeArea())
    }

    private func closeResult() {
        if let onReturnHome { onReturnHome() } else { dismiss() }
    }

    private func showResultWhenClosed() async {
        guard scenePhase != .background else { return }
        do {
            let remaining = expirationDate.timeIntervalSinceNow
            if remaining > 0 {
                try await Task.sleep(for: .seconds(remaining))
            }
            try Task.checkCancellation()
            viewModel.expirePendingVoteIfNeeded(at: Date())
            if remaining > 0 {
                try await Task.sleep(for: .milliseconds(1_200))
            }
            try Task.checkCancellation()
            showsResult = true
        } catch {
            // Navegar fuera o ir a segundo plano cancela la transición.
        }
    }

    private func option(_ title: String, number: Int, state: PollState?, at date: Date) -> some View {
        let summary = canAccessVotes && state?.allowsPercentages == true ? state?.summary : nil
        return PollOptionCard(
            text: title,
            percentage: summary?.percentage(for: number),
            voteCount: summary?.count(for: number),
            isSelected: (viewModel.pendingVoteOption ?? state?.selectedOption ?? viewModel.userVote?.option) == number,
            isWinner: false,
            canVote: requestedOption == nil && viewModel.canVote(at: date) && canAccessVotes,
            action: { requestedOption = number }
        )
    }

    private func liveVoteStatus(state: PollState?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.isLoadingVotes && !viewModel.hasLoadedVotes {
                ProgressView("Conectando los votos…")
                    .tint(pollLime)
            } else if viewModel.hasLoadedVotes {
                let total = viewModel.voteSummary.totalCount
                HStack {
                    Text(total == 0 ? "Sin votos todavía"
                        : total == 1 ? "1 voto" : "\(total) votos")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)

                    Spacer()

                    if state?.allowsPercentages == true {
                        Label("En directo", systemImage: "dot.radiowaves.left.and.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(pollLime)
                    } else if !viewModel.isAuthor, viewModel.userVote == nil {
                        Text("Vota para ver el recuento")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(pollSecondary)
                    }
                }
            }
            if let message = viewModel.votesErrorMessage {
                Text(AppLanguage.localized(message)).font(.subheadline).foregroundStyle(.red)
                Button("Reintentar actualización") { observationRetryVersion += 1 }
                    .tint(pollLime)
            }
            if state?.allowsPercentages == true, viewModel.hasLoadedVotes {
                PollVotersButton(
                    votes: viewModel.votes,
                    answer1: caprice.answer1,
                    answer2: caprice.answer2
                )
            }
        }
        .padding(14)
        .background(pollCardBackground, in: RoundedRectangle(cornerRadius: 16))
    }

    private func remainingSeconds(at date: Date) -> Int {
        max(0, Int(expirationDate.timeIntervalSince(date).rounded(.up)))
    }

    private func formattedTime(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}

struct EditCapriceSheet: View {
    private static let categories = [
        "Compra", "Plan", "Ropa", "Tecnología", "Comida", "Viajes", "Otro"
    ]

    let caprice: Caprice
    let isSaving: Bool
    let errorMessage: String?
    let onSave: (String, String, String, String, Double?) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var type: String
    @State private var question: String
    @State private var answer1: String
    @State private var answer2: String
    @State private var priceText: String
    @State private var isSubmitting = false

    init(
        caprice: Caprice,
        isSaving: Bool,
        errorMessage: String?,
        onSave: @escaping (String, String, String, String, Double?) async -> Bool
    ) {
        self.caprice = caprice
        self.isSaving = isSaving
        self.errorMessage = errorMessage
        self.onSave = onSave
        _type = State(initialValue: caprice.type)
        _question = State(initialValue: caprice.question)
        _answer1 = State(initialValue: caprice.answer1)
        _answer2 = State(initialValue: caprice.answer2)
        _priceText = State(
            initialValue: caprice.price.map {
                String($0).replacingOccurrences(of: ".", with: ",")
            } ?? ""
        )
    }

    private var cleanQuestion: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanAnswer1: String { answer1.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanAnswer2: String { answer2.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var parsedPrice: Double? {
        let value = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        return Double(value.replacingOccurrences(of: ",", with: "."))
    }

    private var validationMessage: String? {
        if cleanQuestion.isEmpty { return "Escribe una pregunta." }
        if cleanQuestion.count < CapriceDraft.minQuestionLength {
            return "La pregunta debe tener al menos 6 caracteres."
        }
        if cleanQuestion.count > CapriceDraft.maxQuestionLength {
            return "La pregunta no puede superar 200 caracteres."
        }
        if cleanAnswer1.isEmpty || cleanAnswer2.isEmpty { return "Escribe las dos opciones." }
        if cleanAnswer1.count > CapriceDraft.maxOptionLength || cleanAnswer2.count > CapriceDraft.maxOptionLength {
            return "Cada opción puede tener hasta 60 caracteres."
        }
        if cleanAnswer1.caseInsensitiveCompare(cleanAnswer2) == .orderedSame {
            return "Las dos opciones deben ser diferentes."
        }
        let rawPrice = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawPrice.isEmpty {
            guard let parsedPrice, parsedPrice.isFinite,
                  parsedPrice >= 0, parsedPrice <= CapriceDraft.maxPrice else {
                return "Escribe un precio válido entre 0 y 1.000.000 €."
            }
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Text("Cancelar")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(minHeight: AccessibilityAudit.minimumHitTarget)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving || isSubmitting)
                    .accessibleHitTarget()

                    Spacer(minLength: 12)

                    Button {
                        Task { await submit() }
                    } label: {
                        HStack(spacing: 8) {
                            if isSaving || isSubmitting {
                                ProgressView().tint(.black)
                            }
                            Text("Guardar cambios")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .frame(minHeight: AccessibilityAudit.minimumHitTarget)
                        .background(Color(red: 212 / 255, green: 1, blue: 0), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(validationMessage != nil || isSaving || isSubmitting)
                    .accessibleHitTarget()
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Text("Editar capricho")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)

                Form {
                    Picker("¿De qué se trata?", selection: $type) {
                        ForEach(Self.categories, id: \.self) { category in
                            Text(AppLanguage.localized(category)).tag(category)
                        }
                    }

                    Section("Tu duda o capricho") {
                        TextField("Pregunta", text: $question, axis: .vertical)
                            .lineLimit(2...5)
                            .onChange(of: question) { _, value in
                                if value.count > CapriceDraft.maxQuestionLength {
                                    question = String(value.prefix(CapriceDraft.maxQuestionLength))
                                }
                            }
                    }

                    Section("Opciones") {
                        TextField("Opción A", text: $answer1)
                            .onChange(of: answer1) { _, value in
                                if value.count > CapriceDraft.maxOptionLength {
                                    answer1 = String(value.prefix(CapriceDraft.maxOptionLength))
                                }
                            }
                        TextField("Opción B", text: $answer2)
                            .onChange(of: answer2) { _, value in
                                if value.count > CapriceDraft.maxOptionLength {
                                    answer2 = String(value.prefix(CapriceDraft.maxOptionLength))
                                }
                            }
                    }

                    Section("Precio opcional") {
                        TextField("Ej. 49,99 €", text: $priceText)
                            .keyboardType(.decimalPad)
                    }

                    if let validationMessage {
                        Text(AppLanguage.localized(validationMessage))
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    if let errorMessage {
                        Text(AppLanguage.localized(errorMessage))
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(Color(red: 15 / 255, green: 15 / 255, blue: 15 / 255))
                .foregroundStyle(.white)
            }
            .background(Color(red: 15 / 255, green: 15 / 255, blue: 15 / 255))
            .toolbar(.hidden, for: .navigationBar)
            .interactiveDismissDisabled(isSaving || isSubmitting)
        }
        .preferredColorScheme(.dark)
    }

    @MainActor
    private func submit() async {
        guard validationMessage == nil, !isSaving, !isSubmitting else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        if await onSave(type, cleanQuestion, cleanAnswer1, cleanAnswer2, parsedPrice) {
            dismiss()
        }
    }
}

#if DEBUG
@MainActor
private final class PreviewPollVoteRepository: VoteRepository {
    private var vote: Vote?
    func observeVotes(capriceID: String) -> AsyncThrowingStream<[Vote], Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(vote.map { [$0] } ?? [])
            continuation.finish()
        }
    }
    func castVote(_ vote: Vote) async throws -> Vote {
        if let previous = self.vote { return previous }
        self.vote = vote
        return vote
    }
    func updateVote(_ vote: Vote) async throws -> Vote {
        guard self.vote != nil else { throw CastVoteError.voteNotFound }
        self.vote = vote
        return vote
    }
    func getUserVote(capriceID: String, voterID: String) async throws -> Vote? { vote }
    func getVotes(capriceID: String) async throws -> [Vote] { vote.map { [$0] } ?? [] }
}

@MainActor
func previewPollViewModel(_ caprice: Caprice, currentUserID: String) -> ActivePollViewModel {
    let repository = PreviewPollVoteRepository()
    return ActivePollViewModel(
        caprice: caprice,
        repository: repository,
        castVoteUseCase: CastVoteUseCase(repository: repository),
        observeVotesUseCase: ObserveVotesUseCase(repository: repository),
        currentUserIDProvider: { currentUserID }
    )
}

#Preview("Votación activa") {
    let caprice = Caprice(
        id: "preview-caprice", userID: "preview-user", type: "Compra",
        question: "¿Me compro estos zapatos?", answer1: "Sí, me los compro", answer2: "No, mejor ahorro",
        timestamp: Int64(Date().timeIntervalSince1970 * 1_000)
    )
    NavigationStack {
        ActivePollView(caprice: caprice, viewModel: previewPollViewModel(caprice, currentUserID: "preview-user"))
    }
    .environment(UserAvatarStore(isEnabled: false))
    .preferredColorScheme(.dark)
}

#Preview("Capricho cerrado de un amigo") {
    let caprice = Caprice(
        id: "preview-friend-caprice", userID: "preview-friend", type: "Compra",
        question: "¿Me compro esta chaqueta?", answer1: "Sí, me la compro", answer2: "No, mejor ahorro",
        timestamp: Int64(Date().addingTimeInterval(-6 * 60).timeIntervalSince1970 * 1_000)
    )
    NavigationStack {
        ActivePollView(caprice: caprice, authorUsername: "amigo", viewModel: previewPollViewModel(caprice, currentUserID: "preview-user"))
    }
    .environment(UserAvatarStore(isEnabled: false))
    .preferredColorScheme(.dark)
}

#Preview("Votación con foto") {
    let sampleImage = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 240)).image { context in
        UIColor.systemTeal.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 240))
        UIImage(systemName: "bag.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal)
            .draw(in: CGRect(x: 140, y: 60, width: 120, height: 120))
    }
    let imageURL = "data:image/png;base64," + (sampleImage.pngData()?.base64EncodedString() ?? "")
    let caprice = Caprice(
        id: "preview-photo-caprice", userID: "preview-user", type: "Compra",
        question: "¿Me compro esta mochila?", answer1: "Sí, me la compro", answer2: "No, mejor ahorro",
        timestamp: Int64(Date().timeIntervalSince1970 * 1_000), imageURL: imageURL
    )
    NavigationStack {
        ActivePollView(caprice: caprice, viewModel: previewPollViewModel(caprice, currentUserID: "preview-user"))
    }
    .environment(UserAvatarStore(isEnabled: false))
    .preferredColorScheme(.dark)
}
#endif
