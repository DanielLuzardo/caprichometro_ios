import SwiftUI

struct GeneralAuthorProfileSheet: View {
    let profile: UserProfile

    @State private var viewModel: SearchUserViewModel

    init(profile: UserProfile) {
        self.profile = profile
        _viewModel = State(
            initialValue: UserProfileComposition.makeSearchUserViewModel()
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                UserAvatarView(
                    userID: profile.id,
                    username: profile.username,
                    photoURL: "",
                    size: 88
                )
                .padding(.top, 12)

                VStack(spacing: 5) {
                    Text(profile.username.prefix(1).uppercased() + profile.username.dropFirst())
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)

                    Text("@\(profile.username)")
                        .font(.system(size: 14))
                        .foregroundStyle(ProfileStyle.secondary)
                        .textSelection(.enabled)
                }

                if !profile.bio.isEmpty {
                    Text(profile.bio)
                        .font(.system(size: 14))
                        .foregroundStyle(ProfileStyle.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.horizontal, 12)
                }

                friendRequestAction

                if let message = viewModel.friendRequestMessage {
                    Text(AppLanguage.localized(message))
                        .font(.system(size: 13))
                        .foregroundStyle(
                            viewModel.friendRequestMessageIsError
                                ? Color.red
                                : ProfileStyle.secondary
                        )
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(ProfileStyle.background.ignoresSafeArea())
        .task(id: profile.id) {
            viewModel.prepareResult(for: profile)
        }
    }

    @ViewBuilder
    private var friendRequestAction: some View {
        if viewModel.isCurrentUserResult {
            Text("Este es tu perfil.")
                .font(.system(size: 14))
                .foregroundStyle(ProfileStyle.secondary)
        } else if viewModel.hasSentFriendRequest {
            Label("Solicitud enviada", systemImage: "checkmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ProfileStyle.lime)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 14))
        } else if viewModel.requestAlreadyExists {
            Label("Solicitud existente", systemImage: "person.2")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ProfileStyle.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(ProfileStyle.surface, in: RoundedRectangle(cornerRadius: 14))
        } else {
            Button {
                Task { await viewModel.sendFriendRequest() }
            } label: {
                Group {
                    if viewModel.isSendingFriendRequest {
                        ProgressView("Enviando solicitud…")
                            .tint(.black)
                    } else {
                        Label("Enviar solicitud", systemImage: "person.badge.plus")
                    }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(ProfileStyle.lime, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(!viewModel.canSendFriendRequest)
        }
    }
}
