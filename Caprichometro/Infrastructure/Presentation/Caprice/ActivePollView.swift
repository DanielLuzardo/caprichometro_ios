import Foundation
import SwiftUI
import UIKit

struct ActivePollView: View {
    let caprice: Caprice
    let authorUsername: String?
    @State private var viewModel: ActivePollViewModel
    @State private var selectedAuthorID: String?
    @State private var requestedOption: Int?
    @State private var loadRetryVersion = 0
    @Environment(FriendRequestsViewModel.self) private var friendships: FriendRequestsViewModel?

    init(
        caprice: Caprice,
        authorUsername: String? = nil,
        viewModel: ActivePollViewModel? = nil
    ) {
        self.caprice = caprice
        self.authorUsername = authorUsername
        _viewModel = State(initialValue: viewModel ?? CapriceComposition.makeActivePollViewModel(caprice: caprice))
    }

    private var activeMessage: String {
        if viewModel.isAuthor { return "Esperando la decisión de tus amigos." }
        return viewModel.userVote == nil ? "Elige una de las dos opciones." : "Tu voto está guardado."
    }

    private var publicationDate: Date {
        Date(timeIntervalSince1970: Double(caprice.timestamp) / 1_000)
    }

    private var expirationDate: Date {
        Date(timeIntervalSince1970: Double(caprice.expirationTimestamp) / 1_000)
    }

    var body: some View {
        TimelineView(.periodic(from: publicationDate, by: 1)) { context in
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
                    Text(caprice.question).font(.title2.bold())
                }

                if !caprice.imageURL.isEmpty {
                    Section("Foto") { CapriceImageView(imageURL: caprice.imageURL) }
                }

                Section("Opciones") {
                    option(caprice.answer1, number: 1, at: context.date)
                    option(caprice.answer2, number: 2, at: context.date)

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
                }

                Section("Estado") {
                    let seconds = remainingSeconds(at: context.date)
                    VStack(spacing: 12) {
                        Text(seconds > 0 ? "Votación en curso" : "Votación cerrada")
                            .font(.headline)
                        Text(formattedTime(seconds))
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(seconds > 0
                            ? activeMessage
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
        .navigationTitle(authorUsername == nil ? "Tu capricho" : "Capricho")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedAuthorID) { userID in
            FriendProfileView(userID: userID).id(userID)
        }
        .onChange(of: friendships?.friends.map { $0.id } ?? []) { _, friendIDs in
            if let selectedAuthorID, !friendIDs.contains(selectedAuthorID) { self.selectedAuthorID = nil }
        }
        .task(id: loadRetryVersion) { await viewModel.loadVote() }
        .task(id: requestedOption) {
            guard let requestedOption else { return }
            defer { self.requestedOption = nil }
            await viewModel.castVote(option: requestedOption)
        }
    }

    private func option(_ title: String, number: Int, at date: Date) -> some View {
        Button { requestedOption = number } label: {
            HStack {
                Label(title, systemImage: number == 1 ? "a.circle" : "b.circle")
                Spacer()
                if viewModel.userVote?.option == number {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(requestedOption != nil || !viewModel.canVote(at: date)
            || friendships?.friends.contains { $0.id == caprice.userID } != true)
        .accessibilityValue(viewModel.userVote?.option == number ? "Tu voto" : "")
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
