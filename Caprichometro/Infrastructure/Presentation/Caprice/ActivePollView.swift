import Foundation
import SwiftUI
import UIKit

struct ActivePollView: View {
    let caprice: Caprice
    let authorUsername: String?
    let authorPhotoURL: String?
    @State private var selectedAuthorID: String?
    @Environment(FriendRequestsViewModel.self) private var friendships: FriendRequestsViewModel?

    init(
        caprice: Caprice,
        authorUsername: String? = nil,
        authorPhotoURL: String? = nil
    ) {
        self.caprice = caprice
        self.authorUsername = authorUsername
        self.authorPhotoURL = authorPhotoURL
    }

    private var activeMessage: String {
        authorUsername == nil
            ? "Esperando la decisión de tus amigos."
            : "La votación sigue abierta."
    }

    private var publicationDate: Date {
        Date(
            timeIntervalSince1970: Double(caprice.timestamp) / 1_000
        )
    }

    private var expirationDate: Date {
        Date(
            timeIntervalSince1970:
                Double(caprice.expirationTimestamp) / 1_000
        )
    }

    var body: some View {
        Form {
            Section("Pregunta") {
                if let authorUsername {
                    Button {
                        selectedAuthorID = caprice.userID
                    } label: {
                        HStack(spacing: 8) {
                            UserAvatarView(
                                userID: caprice.userID,
                                username: authorUsername,
                                photoURL: authorPhotoURL
                                    ?? friendships?.friends.first(where: { $0.id == caprice.userID })?.photoURL
                                    ?? "",
                                size: 36
                            )
                            Text("@\(authorUsername)")
                                .font(.headline)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ver perfil de @\(authorUsername)")
                    .disabled(friendships?.friends.contains { $0.id == caprice.userID } != true)
                }

                Text(caprice.type)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(caprice.question)
                    .font(.title2.bold())
            }

            if !caprice.imageURL.isEmpty {
                Section("Foto") {
                    CapriceImageView(imageURL: caprice.imageURL)
                }
            }

            Section("Opciones") {
                Label(caprice.answer1, systemImage: "a.circle")
                Label(caprice.answer2, systemImage: "b.circle")
            }

            Section("Estado") {
                TimelineView(
                    .periodic(from: publicationDate, by: 1)
                ) { context in
                    let seconds = remainingSeconds(at: context.date)

                    VStack(spacing: 12) {
                        Text(
                            seconds > 0
                                ? "Votación en curso"
                                : "Votación cerrada"
                        )
                        .font(.headline)

                        Text(formattedTime(seconds))
                            .font(
                                .system(
                                    size: 48,
                                    weight: .bold,
                                    design: .rounded
                                )
                            )
                            .monospacedDigit()

                        Text(
                            seconds > 0
                                ? activeMessage
                                : "Cerró el \(expirationDate.formatted(date: .abbreviated, time: .shortened))."
                        )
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
            FriendProfileView(userID: userID)
                .id(userID)
        }
        .onChange(of: friendships?.friends.map { $0.id } ?? []) { _, friendIDs in
            if let selectedAuthorID, !friendIDs.contains(selectedAuthorID) {
                self.selectedAuthorID = nil
            }
        }
    }

    private func remainingSeconds(at date: Date) -> Int {
        let remaining = expirationDate.timeIntervalSince(date)

        return max(0, Int(remaining.rounded(.up)))
    }

    private func formattedTime(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60

        return String(
            format: "%02d:%02d",
            minutes,
            remainingSeconds
        )
    }
}

#Preview("Votación activa") {
    NavigationStack {
        ActivePollView(
            caprice: Caprice(
                id: "preview-caprice",
                userID: "preview-user",
                type: "Compra",
                question: "¿Me compro estos zapatos?",
                answer1: "Sí, me los compro",
                answer2: "No, mejor ahorro",
                timestamp: Int64(
                    Date().timeIntervalSince1970 * 1_000
                )
            )
        )
    }
    .environment(UserAvatarStore(isEnabled: false))
    .preferredColorScheme(.dark)
}

#Preview("Capricho cerrado de un amigo") {
    NavigationStack {
        ActivePollView(
            caprice: Caprice(
                id: "preview-friend-caprice",
                userID: "preview-friend",
                type: "Compra",
                question: "¿Me compro esta chaqueta?",
                answer1: "Sí, me la compro",
                answer2: "No, mejor ahorro",
                timestamp: Int64(
                    Date()
                        .addingTimeInterval(-6 * 60)
                        .timeIntervalSince1970 * 1_000
                )
            ),
            authorUsername: "amigo"
        )
    }
    .environment(UserAvatarStore(isEnabled: false))
    .preferredColorScheme(.dark)
}


#Preview("Votación con foto") {
    let sampleImage = UIGraphicsImageRenderer(
        size: CGSize(width: 400, height: 240)
    ).image { context in
        UIColor.systemTeal.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 240))
        UIImage(systemName: "bag.fill")?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
            .draw(in: CGRect(x: 140, y: 60, width: 120, height: 120))
    }
    let imageURL = "data:image/png;base64,"
        + (sampleImage.pngData()?.base64EncodedString() ?? "")

    NavigationStack {
        ActivePollView(
            caprice: Caprice(
                id: "preview-photo-caprice",
                userID: "preview-user",
                type: "Compra",
                question: "¿Me compro esta mochila?",
                answer1: "Sí, me la compro",
                answer2: "No, mejor ahorro",
                timestamp: Int64(Date().timeIntervalSince1970 * 1_000),
                imageURL: imageURL
            )
        )
    }
    .environment(UserAvatarStore(isEnabled: false))
    .preferredColorScheme(.dark)
}
