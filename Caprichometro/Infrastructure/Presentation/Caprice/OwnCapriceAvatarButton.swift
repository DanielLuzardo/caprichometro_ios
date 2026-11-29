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
            UserAvatarView(
                userID: viewModel.currentUserID ?? "",
                username: viewModel.profile?.username ?? "",
                photoURL: "",
                size: 34
            )
            .padding(5)
            .overlay {
                Circle().strokeBorder(
                    viewModel.activeCaprice == nil ? .clear : lime,
                    lineWidth: 2
                )
            }
            .frame(width: 46, height: 46)
            .contentShape(Circle())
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
