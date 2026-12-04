import SwiftUI

struct ContentView: View {
    let viewModel: AuthViewModel

    @State private var friendRequestsViewModel: FriendRequestsViewModel?
    @State private var sessionCoordinator = SessionCoordinator()
    @Environment(CapriceNotificationRouter.self)
    private var notificationRouter: CapriceNotificationRouter?
    @Environment(CapriceMediaStore.self)
    private var capriceMediaStore: CapriceMediaStore?
    @Environment(UserAvatarStore.self)
    private var userAvatarStore: UserAvatarStore?
    @Environment(InviteNavigationRouter.self)
    private var inviteNavigationRouter: InviteNavigationRouter?

    private struct SessionState: Equatable {
        let isChecking: Bool
        let isLoggedIn: Bool
        let userID: String?
    }

    private var sessionState: SessionState {
        SessionState(
            isChecking: viewModel.isCheckingSession,
            isLoggedIn: viewModel.isLoggedIn,
            userID: viewModel.currentSessionUserID
        )
    }

    @Environment(FriendInvitationRouter.self)
    private var invitationRouter: FriendInvitationRouter?

    private var notificationRoute: Binding<CapriceNotificationRoute?> {
        Binding(
            get: {
                guard viewModel.isLoggedIn, !viewModel.isCheckingSession,
                      friendRequestsViewModel != nil else { return nil }
                return notificationRouter?.pendingRoute
            },
            set: { notificationRouter?.pendingRoute = $0 }
        )
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        Group {
            if viewModel.isCheckingSession {
                ProgressView("Comprobando sesión…")
            } else if viewModel.isLoggedIn {
                if let friendRequestsViewModel {
                    LoggedInView {
                        friendRequestsViewModel.stopObserving()
                        viewModel.signOut()

                        if viewModel.showsSignOutError {
                            friendRequestsViewModel.startObserving()
                        }
                    }
                    .id(viewModel.currentSessionUserID)
                    .environment(friendRequestsViewModel)
                    .environment(sessionCoordinator)
                } else {
                    ProgressView("Preparando sesión…")
                }
            } else {
                AuthView(viewModel: viewModel)
            }
        }
        .sheet(item: notificationRoute) { route in
            if let friendRequestsViewModel {
                NotificationCapriceView(
                    route: route,
                    viewModel: CapriceComposition.makeNotificationDetailViewModel()
                )
                .environment(friendRequestsViewModel)
            }
        }
        .safeAreaInset(edge: .top) {
            if !viewModel.isLoggedIn, invitationRouter?.pendingSearchUsername != nil {
                HStack {
                    Text("Inicia sesión o regístrate para buscar al usuario de la invitación.")
                        .font(.callout)
                    Button("Cancelar") {
                        if let username = invitationRouter?.pendingSearchUsername {
                            invitationRouter?.clearSearch(username: username)
                        }
                    }
                }
                .padding()
                .background(.bar)
            }
        }
        .onAppear(perform: viewModel.startObservingSession)
        .onDisappear(perform: viewModel.stopObservingSession)
        .task(id: sessionState) {
            guard !sessionState.isChecking else { return }

            let currentUserID = sessionState.isLoggedIn ? sessionState.userID : nil
            if let transition = sessionCoordinator.resolveSession(userID: currentUserID) {
                SessionDataCleanup.execute(
                    previousUserID: transition.previousUserID,
                    capriceMediaStore: capriceMediaStore,
                    userAvatarStore: userAvatarStore,
                    friendRequestsViewModel: friendRequestsViewModel,
                    notificationRouter: notificationRouter,
                    inviteNavigationRouter: inviteNavigationRouter
                )
            }
            if sessionState.isLoggedIn, currentUserID != nil {
                if friendRequestsViewModel == nil {
                    friendRequestsViewModel =
                        UserProfileComposition.makeFriendRequestsViewModel()
                }

                friendRequestsViewModel?.startObserving()
            } else {
                friendRequestsViewModel?.stopObserving()
                friendRequestsViewModel = nil
                FirestoreFriendshipRepository.clearBlockCache()
            }
        }
        .alert(
            "Error al cerrar sesión",
            isPresented: $viewModel.showsSignOutError
        ) {
            Button("Entendido", role: .cancel) {
                viewModel.showsSignOutError = false
            }
        } message: {
            Text(AppLanguage.localized(viewModel.signOutError ?? ""))
        }
    }
}

#Preview {
    ContentView(viewModel: AuthComposition.makePreviewViewModel())
}
