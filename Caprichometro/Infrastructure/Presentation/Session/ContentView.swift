import SwiftUI

struct ContentView: View {
    let viewModel: AuthViewModel

    @State private var friendRequestsViewModel: FriendRequestsViewModel?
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

    @State private var hasResolvedSession = false
    @State private var resolvedSessionUserID: String?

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
        .onAppear(perform: viewModel.startObservingSession)
        .onDisappear(perform: viewModel.stopObservingSession)
        .task(id: sessionState) {
            guard !sessionState.isChecking else { return }

            let currentUserID = sessionState.isLoggedIn ? sessionState.userID : nil
            if hasResolvedSession, resolvedSessionUserID != currentUserID {
                SessionDataCleanup.execute(
                    previousUserID: resolvedSessionUserID,
                    capriceMediaStore: capriceMediaStore,
                    userAvatarStore: userAvatarStore,
                    friendRequestsViewModel: friendRequestsViewModel,
                    notificationRouter: notificationRouter,
                    inviteNavigationRouter: inviteNavigationRouter
                )
            }
            hasResolvedSession = true
            resolvedSessionUserID = currentUserID

            if sessionState.isLoggedIn, currentUserID != nil {
                if friendRequestsViewModel == nil {
                    friendRequestsViewModel =
                        UserProfileComposition.makeFriendRequestsViewModel()
                }

                friendRequestsViewModel?.startObserving()
            } else {
                friendRequestsViewModel?.stopObserving()
                friendRequestsViewModel = nil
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
