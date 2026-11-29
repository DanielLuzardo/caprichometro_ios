import SwiftUI

struct FriendProfileOptionsView: View {
    let userID: String
    let username: String
    let photoURL: String
    let isDisabled: Bool
    let onRemoveFriend: () -> Void
    let onBlockUser: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                UserAvatarView(
                    userID: userID,
                    username: username,
                    photoURL: photoURL,
                    size: 40
                )
                Text("@\(username)")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.bottom, 12)

            option("Eliminar amigo", icon: "xmark", color: .white, action: onRemoveFriend)

            Rectangle()
                .fill(ProfileStyle.divider)
                .frame(height: 0.8)

            option(
                "Bloquear usuario",
                icon: "lock",
                color: ProfileStyle.color(0xE5484D),
                action: onBlockUser
            )
        }
        .disabled(isDisabled)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ProfileStyle.sheet)
        .presentationBackground(ProfileStyle.sheet)
        .presentationCornerRadius(28)
        .presentationDetents([.height(260)])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private func option(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .frame(width: 22)
                Text(AppLanguage.localized(title))
                    .font(.system(size: 16, weight: .medium))
            }
            .foregroundStyle(color)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
