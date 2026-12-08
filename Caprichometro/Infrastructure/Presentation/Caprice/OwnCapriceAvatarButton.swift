import SwiftUI

struct OwnCapriceAvatarButton: View {
    let viewModel: OwnActiveCapriceViewModel
    let onOpenCaprice: (Caprice) -> Void
    let onOpenProfile: () -> Void
    private let lime = Color(red: 212.0 / 255, green: 1, blue: 0)

    var body: some View {
        Button {
            if let caprice = viewModel.currentActiveCaprice() {
                onOpenCaprice(caprice)
            } else {
                onOpenProfile()
            }
        } label: {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = viewModel.activeCaprice.map {
                    Double($0.expirationTimestamp) / 1_000 - context.date.timeIntervalSince1970
                } ?? 0
                let progress = CGFloat(min(1, max(0, remaining / 300)))

                UserAvatarView(
                    userID: viewModel.currentUserID ?? "",
                    username: viewModel.profile?.username ?? "",
                    photoURL: "",
                    size: 34
                )
                .padding(5)
                .overlay {
                    if remaining > 0 {
                        Circle().strokeBorder(.white.opacity(0.18), lineWidth: 2)
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(lime, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                }
                .frame(width: 46, height: 46)
                .contentShape(Circle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            viewModel.activeCaprice == nil ? "Ver mi perfil" : "Abrir mi capricho activo"
        )
        .accessibilityValue(
            viewModel.activeCaprice.map { $0.question } ?? "Sin capricho activo"
        )
        .contextMenu {
            Button("Ver mi perfil", systemImage: "person.crop.circle", action: onOpenProfile)
        }
    }
}
