import SwiftUI

struct ContentView: View {
    let viewModel: AuthViewModel

    @State private var friendRequestsViewModel: FriendRequestsViewModel?
    @Environment(CapriceNotificationRouter.self)
    private var notificationRouter: CapriceNotificationRouter?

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
                    VStack {
                        LoggedInView()
                            .environment(friendRequestsViewModel)

                        Button("Cerrar sesión") {
                            friendRequestsViewModel.stopObserving()
                            viewModel.signOut()

                            if viewModel.showsSignOutError {
                                friendRequestsViewModel.startObserving()
                            }
                        }
                        .padding()
                    }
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
