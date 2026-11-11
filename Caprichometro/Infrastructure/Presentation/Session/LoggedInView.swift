import SwiftUI

struct LoggedInView: View {
    let onSignOut: () -> Void

    private enum MainTab: Hashable { case home, create, profile }
    @State private var selectedTab = MainTab.home
    @State private var showsFriendsSearch = false

    init(onSignOut: @escaping () -> Void = {}) {
        self.onSignOut = onSignOut
    }

    @Environment(FriendInvitationRouter.self)
    private var invitationRouter: FriendInvitationRouter?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel: FriendRequestsViewModel?

    @State private var notificationsViewModel =
        CapriceComposition.makeFriendNotificationsViewModel()
    @State private var notificationRetryVersion = 0

    private struct ObservationID: Equatable {
        let isInBackground: Bool
        let friends: [UserProfile]
        let retryVersion: Int
    }

    private var observationID: ObservationID {
        ObservationID(
            isInBackground: scenePhase == .background,
            friends: friendRequestsViewModel?.friends ?? [],
            retryVersion: notificationRetryVersion
        )
    }

    @State private var viewModel = CapriceComposition.makeViewModel()

    @State private var feedViewModel =
        CapriceComposition.makeFeedViewModel()

    @State private var searchViewModel =
        UserProfileComposition.makeSearchUserViewModel()

    @State private var profileViewModel =
        UserProfileComposition.makeProfileViewModel()
    @State private var profileSettingsViewModel =
        UserProfileComposition.makeProfileSettingsViewModel()

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                CapriceFeedView(viewModel: feedViewModel)
                    .navigationDestination(isPresented: $showsFriendsSearch) {
                        SearchUserView(viewModel: searchViewModel)
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            FriendsToolbarButton(
                                searchViewModel: searchViewModel
                            )
                        }
                    }
            }
            .tabItem {
                Label("Inicio", systemImage: "house")
            }
            .tag(MainTab.home)

            NavigationStack {
                CreateCapriceView(viewModel: viewModel, onReturnHome: { selectedTab = .home })
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            FriendsToolbarButton(
                                searchViewModel: searchViewModel
                            )
                        }
                    }
            }
            .tabItem {
                Label("Crear", systemImage: "camera")
            }
            .tag(MainTab.create)

            NavigationStack {
                ProfileView(
                    viewModel: profileViewModel,
                    settingsViewModel: profileSettingsViewModel,
                    searchViewModel: searchViewModel,
                    onSignOut: onSignOut
                )
            }
            .tabItem {
                Label("Perfil", systemImage: "person")
            }
            .tag(MainTab.profile)
        }
        .onOpenURL { url in
            guard url.scheme == "caprichometro", url.host == "invite" else { return }
            invitationRouter?.open(url)
            if let username = FriendInvitationLink.username(from: url) {
                openFriendsSearch(username: username)
            }
        }
        .onChange(of: invitationRouter?.pendingSearchUsername, initial: true) { _, username in
            guard let username else { return }
            openFriendsSearch(username: username)
        }
        .onChange(of: showsFriendsSearch) { _, isPresented in
            if !isPresented, let username = invitationRouter?.pendingSearchUsername {
                invitationRouter?.clearSearch(username: username)
            }
        }
        .preferredColorScheme(.dark)
        .safeAreaInset(edge: .top) {
            if let message = notificationsViewModel.errorMessage {
                HStack {
                    Text(message)
                        .font(.caption)
                    Button("Reintentar") {
                        notificationRetryVersion += 1
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
        }
        .task(id: observationID) {
            if scenePhase == .background {
                notificationsViewModel.reset()
            } else {
                await notificationsViewModel.observe(
                    friends: friendRequestsViewModel?.friends ?? []
                )
            }
        }
    }

    private func openFriendsSearch(username: String) {
        guard selectedTab != .home || !showsFriendsSearch || searchViewModel.username != username else { return }
        searchViewModel.username = username
        selectedTab = .home
        showsFriendsSearch = true
        Task { await searchViewModel.search() }
    }
}

private struct FriendsToolbarButton: View {
    let searchViewModel: SearchUserViewModel

    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel: FriendRequestsViewModel?

    var body: some View {
        let pendingCount = friendRequestsViewModel?.requests.count ?? 0

        NavigationLink {
            SearchUserView(viewModel: searchViewModel)
        } label: {
            Image(systemName: "person.2")
                .frame(width: 44, height: 44)
                .overlay(alignment: .topTrailing) {
                    if pendingCount > 0 {
                        Text("\(pendingCount)")
                            .font(.caption2.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(.red, in: Capsule())
                            .fixedSize()
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Buscar amigos")
        .accessibilityValue(
            pendingCount == 1
                ? "1 solicitud pendiente"
                : "\(pendingCount) solicitudes pendientes"
        )
    }
}

#Preview {
    LoggedInView()
}
