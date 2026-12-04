import SwiftUI

struct FriendProfileView: View {
    let userID: String
    private let onFriendRemoved: (() -> Void)?
    private let onUserBlocked: (() -> Void)?
    @State private var viewModel: ProfileViewModel
    @Environment(FriendRequestsViewModel.self) private var friendships
    @Environment(\.dismiss) private var dismiss
    @State private var showsOptions = false
    @State private var pendingAction: FriendAction?
    @State private var requestedAction: FriendAction?
    @State private var presentedAlert: ProfileAlert?

    private enum FriendAction: Hashable {
        case remove, block

        var title: String {
            switch self {
            case .remove: "¿Eliminar amigo?"
            case .block: "¿Bloquear usuario?"
            }
        }

        var buttonTitle: String {
            switch self {
            case .remove: "Eliminar"
            case .block: "Bloquear"
            }
        }

        var progressTitle: String {
            switch self {
            case .remove: "Eliminando amistad…"
            case .block: "Bloqueando usuario…"
            }
        }
    }

    private enum ProfileAlert: Identifiable {
        case confirmation(FriendAction, UserProfile)
        case failure(String)

        var id: String {
            switch self {
            case .confirmation: "confirmation"
            case .failure: "failure"
            }
        }
    }

    init(
        userID: String,
        onFriendRemoved: (() -> Void)? = nil,
        onUserBlocked: (() -> Void)? = nil
    ) {
        self.userID = userID
        self.onFriendRemoved = onFriendRemoved
        self.onUserBlocked = onUserBlocked
        _viewModel = State(initialValue: UserProfileComposition.makeProfileViewModel(targetUserID: userID))
    }

    private var friend: UserProfile? {
        friendships.friends.first { $0.id == userID }
    }

    private var isFriendAvailable: Bool { friend != nil }
    private var isPerformingAction: Bool { requestedAction != nil }

    var body: some View {
        Group {
            if isFriendAvailable {
                ProfileView(
                    viewModel: viewModel,
                    onOpenFriendOptions: { showsOptions = true },
                    isFriendActionDisabled: friendships.isProcessingFriendship || isPerformingAction
                )
                .disabled(isPerformingAction)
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
        .sheet(isPresented: $showsOptions, onDismiss: presentPendingConfirmation) {
            if let friend {
                FriendProfileOptionsView(
                    userID: friend.id,
                    username: friend.username,
                    photoURL: friend.photoURL,
                    isDisabled: friendships.isProcessingFriendship || isPerformingAction,
                    onRemoveFriend: { select(.remove) },
                    onBlockUser: { select(.block) }
                )
            }
        }
        .alert(item: $presentedAlert) { alert in
            switch alert {
            case let .confirmation(action, friend):
                Alert(
                    title: Text(AppLanguage.localized(action.title)),
                    message: Text(action == .remove
                        ? "Ya no verás los caprichos de @\(friend.username) ni podrá ver los tuyos."
                        : "Se eliminará la amistad y no podréis enviaros solicitudes hasta desbloquear."),
                    primaryButton: .destructive(Text(AppLanguage.localized(action.buttonTitle))) {
                        guard !friendships.isProcessingFriendship, !isPerformingAction else { return }
                        requestedAction = action
                    },
                    secondaryButton: .cancel(Text("Cancelar"))
                )
            case let .failure(message):
                Alert(
                    title: Text("No se pudo completar la acción"),
                    message: Text(AppLanguage.localized(message)),
                    dismissButton: .default(Text("Aceptar"))
                )
            }
        }
        .overlay {
            if let requestedAction {
                ProgressView(AppLanguage.localized(requestedAction.progressTitle))
                    .tint(ProfileStyle.lime)
                    .foregroundStyle(.white)
                    .padding(24)
                    .background(ProfileStyle.sheet, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .task(id: requestedAction) {
            guard let requestedAction else { return }
            defer { self.requestedAction = nil }
            guard let friend else { return }

            let succeeded: Bool
            switch requestedAction {
            case .remove:
                succeeded = await friendships.removeFriend(friend)
            case .block:
                succeeded = await friendships.blockUser(friend)
            }

            guard !Task.isCancelled else { return }
            if succeeded {
                switch requestedAction {
                case .remove: onFriendRemoved?()
                case .block: onUserBlocked?()
                }
                dismiss()
            } else if isFriendAvailable {
                presentedAlert = .failure(friendships.errorMessage ?? "Inténtalo de nuevo.")
            }
        }
        .onChange(of: isFriendAvailable) { _, available in
            if !available {
                showsOptions = false
                pendingAction = nil
                presentedAlert = nil
            }
        }
    }

    private func select(_ action: FriendAction) {
        pendingAction = action
        showsOptions = false
    }

    private func presentPendingConfirmation() {
        let action = pendingAction
        pendingAction = nil
        guard let action, let friend, !friendships.isProcessingFriendship, !isPerformingAction else { return }
        presentedAlert = .confirmation(action, friend)
    }
}
