import SwiftUI

struct LoggedInView: View {
    let onSignOut: () -> Void

    private enum MainTab: Hashable { case home, create, profile }
    @State private var selectedTab = MainTab.home
    @State private var selectedFeed: CapriceFeedSelection = .friends
    @State private var showsFeedFriendsSearch = false
    @State private var homeNavigationID = 0
    @State private var profileNavigationID = 0
    @State private var profilePath = NavigationPath()

    init(onSignOut: @escaping () -> Void = {}) {
        self.onSignOut = onSignOut
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel: FriendRequestsViewModel?
    @Environment(InviteNavigationRouter.self)
    private var inviteNavigationRouter: InviteNavigationRouter?
    @Environment(SessionCoordinator.self)
    private var sessionCoordinator: SessionCoordinator?

    @State private var notificationsViewModel =
        CapriceComposition.makeFriendNotificationsViewModel()
    @State private var ownCommentNotificationsViewModel =
        CapriceComposition.makeOwnCommentNotificationsViewModel()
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

    private struct CommentNotificationObservationID: Equatable {
        let isInBackground: Bool
        let userID: String?
    }

    private var commentNotificationObservationID: CommentNotificationObservationID {
        CommentNotificationObservationID(
            isInBackground: scenePhase == .background,
            userID: feedViewModel.currentUserID
        )
    }

    private struct FriendsStartupID: Equatable {
        let userID: String?
        let resolvedUserID: String?
        let friends: [UserProfile]
        let friendsLoaded: Bool
    }

    private var friendsStartupID: FriendsStartupID {
        FriendsStartupID(
            userID: feedViewModel.currentUserID,
            resolvedUserID: sessionCoordinator?.currentUserID,
            friends: friendRequestsViewModel?.friends.sorted { $0.id < $1.id } ?? [],
            friendsLoaded: friendRequestsViewModel?.hasLoadedFriends ?? false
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
                    selectedFeed: $selectedFeed,
                    onSearchFriends: { showsFeedFriendsSearch = true },
                    ownCapriceViewModel: ownCapriceViewModel,
                    onOpenProfile: { openTabRoot(.profile) },
                    onRetryOwnCaprice: { ownCapriceRetryVersion += 1 }
                )
                .navigationDestination(isPresented: $showsFeedFriendsSearch) {
                    SearchUserView(viewModel: searchViewModel, onOpenOwnProfile: { openTabRoot(.profile) })
                        .toolbar(.visible, for: .navigationBar)
                }
            }
            .toolbar(.hidden, for: .tabBar)
            .tabItem {
                Label("Inicio", systemImage: "house")
            }
            .id(homeNavigationID)
            .tag(MainTab.home)

            NavigationStack {
                CreateCapriceView(
                    viewModel: viewModel,
                    onReturnHome: { openTabRoot(.home) },
                    onOpenOwnProfile: { openTabRoot(.profile) }
                )
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            FriendsToolbarButton(
                                searchViewModel: searchViewModel,
                                onOpenOwnProfile: { openTabRoot(.profile) }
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
            .id(profileNavigationID)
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
        .task(id: friendsStartupID) {
            let startup = friendsStartupID
            guard startup.friendsLoaded,
                  let userID = startup.userID,
                  startup.resolvedUserID == userID,
                  let sessionCoordinator else { return }

            await sessionCoordinator.startFriendsFeed(
                userID: userID,
                friends: startup.friends
            ) {
                await feedViewModel.refreshFriendsLocationOnForeground()
                await feedViewModel.loadIfNeeded(friends: startup.friends)
            }
            if feedViewModel.hasSettledInitialLoadForCurrentUser {
                sessionCoordinator.markStartupReady(userID: userID)
            }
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
        .task(id: commentNotificationObservationID) {
            let observation = commentNotificationObservationID
            guard !observation.isInBackground, let userID = observation.userID else {
                ownCommentNotificationsViewModel.reset()
                return
            }
            await ownCommentNotificationsViewModel.observe(for: userID)
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            guard oldPhase != .active, newPhase == .active,
                  let userID = feedViewModel.currentUserID,
                  let sessionCoordinator else { return }
            Task {
                await sessionCoordinator.runSessionRecovery(
                    userID: userID,
                    appIsActive: true
                ) {
                    await feedViewModel.refreshFriendsLocationOnForeground()
                    if connectivityMonitor.isConnected {
                        await reloadVisibleContent(userID: userID)
                    }
                }
            }
        }
        .onChange(of: connectivityMonitor.isConnected) { wasConnected, isConnected in
            guard !wasConnected, isConnected, scenePhase == .active,
                  let userID = feedViewModel.currentUserID,
                  let sessionCoordinator else { return }
            Task {
                await sessionCoordinator.runSessionRecovery(
                    userID: userID,
                    appIsActive: true
                ) {
                    await reloadVisibleContent(userID: userID)
                }
            }
        }
    }

    private func reloadVisibleContent(userID: String) async {
        switch selectedTab {
        case .home:
            if selectedFeed == .friends {
                await feedViewModel.load()
            } else {
                let friendIDs = friendRequestsViewModel?.friends.map(\.id).sorted() ?? []
                await nearbyFeedViewModel.load(userID: userID, friendIDs: friendIDs)
            }
        case .profile:
            guard profilePath.isEmpty, !profileViewModel.isLoading else { return }
            await profileViewModel.load()
        case .create:
            break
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
            .frame(minHeight: AccessibilityAudit.minimumHitTarget)
            .offset(y: 2)
        }
        .background(AccessibilityPalette.color(AccessibilityPalette.tabBarBackground).ignoresSafeArea(edges: .bottom))
    }

    private func openTabRoot(_ tab: MainTab) {
        switch tab {
        case .home:
            showsFeedFriendsSearch = false
            homeNavigationID += 1
        case .profile:
            profilePath = NavigationPath()
            profileNavigationID += 1
        case .create:
            break
        }
        selectedTab = tab
    }

    private func tabButton(
        _ title: String,
        icon: String,
        selectedIcon: String,
        tab: MainTab
    ) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            openTabRoot(tab)
        } label: {
            Image(systemName: isSelected ? selectedIcon : icon)
                .symbolVariant(.none)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(
                    isSelected
                        ? AccessibilityPalette.color(AccessibilityPalette.profileAccent)
                        : AccessibilityPalette.color(AccessibilityPalette.inactiveTabIcon)
                )
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibleHitTarget()
    }

    private func openFriendsSearch(username: String) {
        guard selectedTab != .home || !showsFeedFriendsSearch || searchViewModel.username != username else { return }
        searchViewModel.username = username
        selectedTab = .home
        showsFeedFriendsSearch = true
        Task { await searchViewModel.search() }
    }
}

private struct FriendsToolbarButton: View {
    let searchViewModel: SearchUserViewModel
    let onOpenOwnProfile: () -> Void

    @Environment(FriendRequestsViewModel.self)
    private var friendRequestsViewModel: FriendRequestsViewModel?

    var body: some View {
        let pendingCount = friendRequestsViewModel?.requests.count ?? 0

        NavigationLink {
            SearchUserView(viewModel: searchViewModel, onOpenOwnProfile: onOpenOwnProfile)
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
                            .background(AccessibilityPalette.color(AccessibilityPalette.requestBadgeBackground), in: Capsule())
                            .fixedSize()
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Buscar amigos")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(
            pendingCount == 1
                ? "1 solicitud pendiente"
                : "\(pendingCount) solicitudes pendientes"
        )
        .accessibleHitTarget()
    }
}

#Preview {
    LoggedInView()
}
