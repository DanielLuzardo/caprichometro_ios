import SwiftUI

struct LoggedInView: View {
    let onSignOut: () -> Void

    private enum MainTab: Hashable { case home, create, profile }
    @State private var selectedTab = MainTab.home
    @State private var showsFeedFriendsSearch = false
    @State private var profilePath = NavigationPath()

    init(onSignOut: @escaping () -> Void = {}) {
        self.onSignOut = onSignOut
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel: FriendRequestsViewModel?
    @Environment(InviteNavigationRouter.self)
    private var inviteNavigationRouter: InviteNavigationRouter?

    @State private var notificationsViewModel =
        CapriceComposition.makeFriendNotificationsViewModel()
    @State private var notificationRetryVersion = 0
    @State private var connectivityMonitor = NetworkConnectivityMonitor()

    private struct ObservationID: Equatable {
        let isInBackground: Bool
        let userID: String?
        let initialFeedReady: Bool
        let friends: [UserProfile]
        let retryVersion: Int
    }

    private var observationID: ObservationID {
        ObservationID(
            isInBackground: scenePhase == .background,
            userID: feedViewModel.currentUserID,
            initialFeedReady: feedViewModel.hasSettledInitialLoadForCurrentUser,
            friends: friendRequestsViewModel?.friends ?? [],
            retryVersion: notificationRetryVersion
        )
    }

    @State private var ownCapriceViewModel = CapriceComposition.makeOwnActiveCapriceViewModel()
    @State private var ownCapriceRetryVersion = 0

    private struct OwnObservationID: Equatable {
        let userID: String?
        let isInBackground: Bool
        let retryVersion: Int
    }

    private var ownObservationID: OwnObservationID {
        OwnObservationID(
            userID: ownCapriceViewModel.currentUserID,
            isInBackground: scenePhase == .background,
            retryVersion: ownCapriceRetryVersion
        )
    }

    @State private var viewModel = CapriceComposition.makeViewModel()

    @State private var feedViewModel =
        CapriceComposition.makeFeedViewModel()
    @State private var nearbyFeedViewModel =
        CapriceComposition.makeNearbyFeedViewModel()

    @State private var searchViewModel =
        UserProfileComposition.makeSearchUserViewModel()

    @State private var profileViewModel =
        UserProfileComposition.makeProfileViewModel()
    @State private var profileSettingsViewModel =
        UserProfileComposition.makeProfileSettingsViewModel()

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                CapriceFeedView(
                    viewModel: feedViewModel,
                    nearbyViewModel: nearbyFeedViewModel,
                    onSearchFriends: { showsFeedFriendsSearch = true },
                    ownCapriceViewModel: ownCapriceViewModel,
                    onOpenProfile: {
                        profilePath = NavigationPath()
                        selectedTab = .profile
                    },
                    onRetryOwnCaprice: { ownCapriceRetryVersion += 1 }
                )
                .navigationDestination(isPresented: $showsFeedFriendsSearch) {
                    SearchUserView(viewModel: searchViewModel)
                        .toolbar(.visible, for: .navigationBar)
                }
            }
            .toolbar(.hidden, for: .tabBar)
            .tabItem {
                Label("Inicio", systemImage: "house")
            }
            .tag(MainTab.home)

            NavigationStack {
                CreateCapriceView(
                    viewModel: viewModel,
                    onReturnHome: { selectedTab = .home },
                    onOpenOwnProfile: {
                        profilePath = NavigationPath()
                        selectedTab = .profile
                    }
                )
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            FriendsToolbarButton(
                                searchViewModel: searchViewModel
                            )
                        }
                    }
            }
            .toolbar(.hidden, for: .tabBar)
            .tabItem {
                Label("Crear", systemImage: "camera")
            }
            .tag(MainTab.create)

            NavigationStack(path: $profilePath) {
                ProfileView(
                    viewModel: profileViewModel,
                    settingsViewModel: profileSettingsViewModel,
                    searchViewModel: searchViewModel,
                    onSignOut: onSignOut
                )
            }
            .toolbar(.hidden, for: .tabBar)
            .tabItem {
                Label("Perfil", systemImage: "person")
            }
            .tag(MainTab.profile)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomNavigationBar
        }
        .preferredColorScheme(.dark)
        .environment(connectivityMonitor)
        .task {
            connectivityMonitor.start()
        }
        .task(id: ownObservationID) {
            guard !ownObservationID.isInBackground else { return }
            await ownCapriceViewModel.observe()
        }
        .task(id: inviteNavigationRouter?.pendingUsername) {
            guard let username = inviteNavigationRouter?.pendingUsername else { return }
            selectedTab = .home
            searchViewModel.username = username
            showsFeedFriendsSearch = true
            await searchViewModel.search()
            inviteNavigationRouter?.clearPendingInvite()
        }
        .task(id: ownCapriceViewModel.activeCaprice) {
            await ownCapriceViewModel.waitForExpiration()
        }
        .onChange(of: viewModel.createdCaprice) { _, caprice in
            if let caprice { ownCapriceViewModel.recordCreatedCaprice(caprice) }
        }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 0) {
                if !connectivityMonitor.isConnected {
                    HStack(spacing: 8) {
                        Image(systemName: "wifi.slash")
                            .accessibilityHidden(true)
                        Text("Sin conexión. El contenido puede no estar actualizado.")
                            .font(.caption)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Color.orange.opacity(0.18))
                }

                if let message = notificationsViewModel.errorMessage {
                    HStack {
                        Text(AppLanguage.localized(message))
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
        }
        .task(id: observationID) {
            if scenePhase == .background {
                notificationsViewModel.reset()
            } else if observationID.initialFeedReady {
                await notificationsViewModel.observe(
                    friends: friendRequestsViewModel?.friends ?? []
                )
            }
        }
    }

    private var bottomNavigationBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color(white: 0.13))
                .frame(height: 1)
                .padding(.horizontal, 28)

            HStack(spacing: 0) {
                tabButton("Inicio", icon: "house", selectedIcon: "house.fill", tab: .home)
                tabButton("Crear", icon: "camera", selectedIcon: "camera.fill", tab: .create)
                tabButton("Perfil", icon: "person", selectedIcon: "person.fill", tab: .profile)
            }
            .padding(.horizontal, 20)
            .frame(height: 36)
            .offset(y: 2)
        }
        .background(Color(white: 0.035).ignoresSafeArea(edges: .bottom))
    }

    private func tabButton(
        _ title: String,
        icon: String,
        selectedIcon: String,
        tab: MainTab
    ) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            selectedTab = tab
        } label: {
            Image(systemName: isSelected ? selectedIcon : icon)
                .symbolVariant(.none)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(
                    isSelected
                        ? Color(red: 0.79, green: 0.96, blue: 0.40)
                        : Color(red: 124.0 / 255, green: 124.0 / 255, blue: 128.0 / 255)
                )
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
