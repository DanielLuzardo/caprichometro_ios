import SwiftUI

struct ContentView: View {
    let viewModel: AuthViewModel

    @State private var friendRequestsViewModel: FriendRequestsViewModel?
    @Environment(CapriceNotificationRouter.self)
    private var notificationRouter: CapriceNotificationRouter?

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
        .task(id: viewModel.isLoggedIn) {
            if viewModel.isLoggedIn {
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
            Text(viewModel.signOutError ?? "")
        }
    }
}

#Preview {
    ContentView(viewModel: AuthComposition.makePreviewViewModel())
}
