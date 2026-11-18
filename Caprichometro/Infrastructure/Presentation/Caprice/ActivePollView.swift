import Foundation
import SwiftUI
import UIKit

struct ActivePollView: View {
    let caprice: Caprice
    let authorUsername: String?
    let onReturnHome: (() -> Void)?
    @State private var viewModel: ActivePollViewModel
    @State private var placeNameViewModel: ApproximatePlaceNameViewModel
    @State private var showsResult: Bool
    @State private var showsPhoto = false
    @Environment(\.dismiss) private var dismiss
    @State private var selectedAuthorID: String?
    @State private var requestedOption: Int?
    @State private var loadRetryVersion = 0
    @State private var observationRetryVersion = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(FriendRequestsViewModel.self) private var friendships: FriendRequestsViewModel?

    init(
        caprice: Caprice,
        authorUsername: String? = nil,
        viewModel: ActivePollViewModel? = nil,
        onReturnHome: (() -> Void)? = nil
    ) {
        self.caprice = caprice
        self.authorUsername = authorUsername
        self.onReturnHome = onReturnHome
        _showsResult = State(initialValue: Int64(Date().timeIntervalSince1970 * 1_000) >= caprice.expirationTimestamp)
        _viewModel = State(initialValue: viewModel ?? CapriceComposition.makeActivePollViewModel(caprice: caprice))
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

    private var canAccessVotes: Bool {
        guard let userID = viewModel.currentUserID,
              caprice.isVisible(to: userID) else { return false }
        return viewModel.isAuthor
            || caprice.nearbyCell?.isEmpty == false
            || friendships?.friends.contains { $0.id == caprice.userID } == true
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
        case .author: "Tus amigos están votando en directo."
        case .voted: "¡Ya has votado! Esperando a los demás."
        default: "Elige una de las dos opciones."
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

    var body: some View {
        ZStack {
            if !canAccessVotes {
                unavailableContent
            } else if showsResult {
                ResultView(
                    caprice: caprice,
                    authorUsername: authorUsername,
                    viewModel: viewModel,
                    hasAccess: canAccessVotes,
                    canOpenAuthorProfile: !viewModel.isAuthor
                        && friendships?.friends.contains { $0.id == caprice.userID } == true,
                    onOpenAuthorProfile: { selectedAuthorID = caprice.userID },
                    onOpenPhoto: { showsPhoto = true },
                    approximateLocationDescription: approximatePlaceLabel,
                    onClose: closeResult,
                    onRetry: { observationRetryVersion += 1 }
                )
            } else {
                pollContent
            }
        }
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
            FullScreenImageViewer(imageURL: caprice.imageURL)
        }
        .navigationTitle(showsResult ? "El veredicto" : (authorUsername == nil ? "Tu capricho" : "Capricho"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(showsResult ? .hidden : .visible, for: .navigationBar)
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
            guard phase == .active else { return }
            Task { await placeNameViewModel.load(cellID: effectiveLocationCell) }
        }
        .task(id: requestedOption) {
            guard let requestedOption else { return }
            defer { self.requestedOption = nil }
            await viewModel.castVote(option: requestedOption)
        }
    }

    private var pollContent: some View {
        TimelineView(.periodic(from: publicationDate, by: 1)) { context in
            let state = viewModel.pollState(at: context.date)
            Form {
                Section("Pregunta") {
                    if let authorUsername {
                        Button { selectedAuthorID = caprice.userID } label: {
                            Text("@\(authorUsername)").font(.headline)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ver perfil de @\(authorUsername)")
                        .disabled(friendships?.friends.contains { $0.id == caprice.userID } != true)
                    }
                    Text(caprice.type).font(.subheadline).foregroundStyle(.secondary)
                    if let approximatePlaceLabel {
                        Label(approximatePlaceLabel, systemImage: "mappin.and.ellipse")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Text(caprice.question).font(.title2.bold())
                    if let price = caprice.price {
                        CapricePriceLabel(price: price)
                    }
                }

                if !caprice.imageURL.isEmpty {
                    Section("Foto") {
                        Button { showsPhoto = true } label: {
                            CapriceImageView(imageURL: caprice.imageURL, contentMode: .fill)
                                .frame(height: 260)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ampliar foto del capricho")
                    }
                }

                Section("Opciones") {
                    option(caprice.answer1, number: 1, state: state, at: context.date)
                    option(caprice.answer2, number: 2, state: state, at: context.date)

                    if viewModel.isLoadingVote {
                        ProgressView("Comprobando tu voto…")
                    } else if viewModel.isCastingVote {
                        ProgressView("Guardando voto…")
                    } else if viewModel.userVote != nil {
                        Label("Tu voto está guardado.", systemImage: "checkmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if let message = viewModel.errorMessage {
                        Text(message).font(.subheadline).foregroundStyle(.red)
                        if !viewModel.hasLoadedVote {
                            Button("Reintentar") { loadRetryVersion += 1 }
                                .disabled(viewModel.isLoadingVote || viewModel.isCastingVote)
                        }
                    }
                    if canAccessVotes { liveVoteStatus(state: state) }
                }

                Section("Estado") {
                    let seconds = state.map { Int((Double($0.remainingMillis) / 1_000).rounded(.up)) }
                        ?? remainingSeconds(at: context.date)
                    VStack(spacing: 12) {
                        Text(seconds > 0 ? "Votación en curso" : "Votación cerrada")
                            .font(.headline)
                        Text(formattedTime(seconds))
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(seconds > 0
                            ? activeMessage(for: state)
                            : "Cerró el \(expirationDate.formatted(date: .abbreviated, time: .shortened)).")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical)
                }
            }
        }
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
        guard !showsResult, scenePhase != .background else { return }
        do {
            let remaining = expirationDate.timeIntervalSinceNow
            if remaining > 0 {
                try await Task.sleep(for: .seconds(remaining))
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
            label: number == 1 ? "A" : "B",
            text: title,
            percentage: summary?.percentage(for: number),
            voteCount: summary?.count(for: number),
            isSelected: (state?.selectedOption ?? viewModel.userVote?.option) == number,
            isWinner: false,
            canVote: requestedOption == nil && viewModel.canVote(at: date) && canAccessVotes,
            action: { requestedOption = number }
        )
        .listRowInsets(EdgeInsets(top: 6, leading: 2, bottom: 6, trailing: 2))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func liveVoteStatus(state: PollState?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if viewModel.isLoadingVotes && !viewModel.hasLoadedVotes {
                ProgressView("Conectando los votos…")
            } else if viewModel.hasLoadedVotes {
                let total = viewModel.voteSummary.totalCount
                Text(total == 0 ? "Todavía no hay votos de amigos"
                    : total == 1 ? "1 amigo ha opinado" : "\(total) amigos han opinado")
                    .font(.subheadline.bold())
                Text(state?.allowsPercentages == true
                    ? "Los votos se actualizan en directo."
                    : "Vota para ver los porcentajes de tus amigos.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let message = viewModel.votesErrorMessage {
                Text(message).font(.subheadline).foregroundStyle(.red)
                Button("Reintentar actualización") { observationRetryVersion += 1 }
            }
            if state?.allowsPercentages == true, viewModel.hasLoadedVotes {
                PollVotersButton(
                    votes: viewModel.votes,
                    answer1: caprice.answer1,
                    answer2: caprice.answer2
                )
            }
        }
        .padding(.vertical, 6)
    }

    private func remainingSeconds(at date: Date) -> Int {
        max(0, Int(expirationDate.timeIntervalSince(date).rounded(.up)))
    }

    private func formattedTime(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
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
    func getUserVote(capriceID: String, voterID: String) async throws -> Vote? { vote }
    func getVotes(capriceID: String) async throws -> [Vote] { vote.map { [$0] } ?? [] }
}

@MainActor
private func previewPollViewModel(_ caprice: Caprice, currentUserID: String) -> ActivePollViewModel {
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
    .preferredColorScheme(.dark)
}
#endif
