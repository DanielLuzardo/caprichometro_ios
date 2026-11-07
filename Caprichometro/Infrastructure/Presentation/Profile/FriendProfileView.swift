import SwiftUI

struct FriendProfileView: View {
    let userID: String
    @State private var viewModel: ProfileViewModel
    @Environment(FriendRequestsViewModel.self) private var friendships
    @Environment(\.dismiss) private var dismiss

    init(userID: String) {
        self.userID = userID
        _viewModel = State(initialValue: UserProfileComposition.makeProfileViewModel(targetUserID: userID))
    }

    private var isFriendAvailable: Bool {
        friendships.friends.contains { $0.id == userID }
    }

    var body: some View {
        Group {
            if isFriendAvailable {
                ProfileView(viewModel: viewModel)
            } else {
                VStack(spacing: 24) {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "arrow.left")
                                .font(.system(size: 24))
                                .frame(width: 36, height: 36)
                        }
                        .accessibilityLabel("Volver")
                        Spacer()
                    }
                    .padding(.top, 12)

                    ContentUnavailableView(
                        "Perfil no disponible",
                        systemImage: "person.crop.circle.badge.xmark",
                        description: Text("Esta persona ya no aparece entre tus amigos.")
                    )
                    Spacer()
                }
                .padding(.horizontal, 18)
                .foregroundStyle(.white)
                .background(ProfileStyle.background.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
            }
        }
    }
}
