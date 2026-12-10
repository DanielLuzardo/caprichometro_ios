//
//  CapriceFeedView.swift
//  Caprichometro
//
//  Created by Danii on 02/11/2026.
//


import Foundation
import SwiftUI
import UIKit

enum CapriceFeedSelection: Hashable {
    case friends
    case nearby
}

enum CapriceFeedFormatting {
    static func pollStatus(closingAt date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds > 0 {
            let minutes = Int((seconds / 60).rounded(.up))
            return minutes == 1 ? "Queda 1 min" : "Quedan \(minutes) min"
        }

        let age = timeAgo(from: date, to: now)
        return age == "Ahora" ? "Cerró ahora" : "Cerró hace \(age)"
    }

    static func timeAgo(from date: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))

        if seconds < 60 {
            return "Ahora"
        }

        if seconds < 3_600 {
            return "\(seconds / 60) min"
        }

        if seconds < 86_400 {
            let hours = seconds / 3_600
            return hours == 1 ? "1 hora" : "\(hours) horas"
        }

        let days = seconds / 86_400
        return days == 1 ? "1 día" : "\(days) días"
    }
}

struct CapriceFeedView: View {
    let viewModel: CapriceFeedViewModel
    let nearbyViewModel: NearbyCapriceFeedViewModel
    let onSearchFriends: () -> Void
    let ownCapriceViewModel: OwnActiveCapriceViewModel
    let onOpenProfile: () -> Void
    let onRetryOwnCaprice: () -> Void
    @State private var pollResultViewModel: FeedPollResultViewModel
    @Environment(FriendRequestsViewModel.self) private var friendships
    @State private var selectedFriendID: String?
    @State private var selectedSheet: FeedSheetRoute?
    @State private var selectedPoll: PollRoute?
    @State private var selectedPollAuthor: UserProfile?
    @State private var selectedPhoto: PhotoRoute?
    @Binding private var selectedFeed: CapriceFeedSelection
    @State private var isLocationBannerDismissed = false
    @Environment(\.openURL) private var openURL

    init(
        viewModel: CapriceFeedViewModel,
        nearbyViewModel: NearbyCapriceFeedViewModel,
        selectedFeed: Binding<CapriceFeedSelection> = .constant(.friends),
        onSearchFriends: @escaping () -> Void,
        ownCapriceViewModel: OwnActiveCapriceViewModel,
        onOpenProfile: @escaping () -> Void,
        onRetryOwnCaprice: @escaping () -> Void,
        feedPollResultViewModel: FeedPollResultViewModel? = nil
    ) {
        self.viewModel = viewModel
        self.nearbyViewModel = nearbyViewModel
        _selectedFeed = selectedFeed
        self.onSearchFriends = onSearchFriends
        self.ownCapriceViewModel = ownCapriceViewModel
        self.onOpenProfile = onOpenProfile
        self.onRetryOwnCaprice = onRetryOwnCaprice
        _pollResultViewModel = State(
            initialValue: feedPollResultViewModel
                ?? CapriceComposition.makeFeedPollResultViewModel()
        )
    }

    private struct NearbyLoadID: Hashable {
        let userID: String?
        let feed: CapriceFeedSelection
        let friendIDs: [String]
        let blockedIDs: [String]
    }

    private var nearbyLoadID: NearbyLoadID {
        NearbyLoadID(
            userID: viewModel.currentUserID,
            feed: selectedFeed,
            friendIDs: friendships.friends.map(\.id).sorted(),
            blockedIDs: friendships.blockedUserIDs.sorted()
        )
    }

    private static let distantFeedThresholdMeters = 50_000.0

    private var visibleItems: [CapriceFeedItem] {
        selectedFeed == .friends ? viewModel.items : nearbyViewModel.items
    }

    private var nearbyItems: [CapriceFeedItem] {
        visibleItems.filter {
            ($0.approximateDistanceMeters ?? 0) <= Self.distantFeedThresholdMeters
        }
    }

    private var distantNearbyItems: [CapriceFeedItem] {
        visibleItems.filter {
            ($0.approximateDistanceMeters ?? 0) > Self.distantFeedThresholdMeters
        }
    }

    private var isFeedLoading: Bool {
        selectedFeed == .friends
            ? (viewModel.isLoading
                || viewModel.isRevealingItems
                || (!friendships.hasLoadedFriends && friendships.errorMessage == nil))
            : (nearbyViewModel.isLoading
                || nearbyViewModel.isLoadingNextPage
                || nearbyViewModel.isRevealingItems)
    }

    private var feedErrorMessage: String? {
        if selectedFeed == .friends {
            if !friendships.hasLoadedFriends {
                return friendships.errorMessage ?? viewModel.errorMessage
            }
            return viewModel.errorMessage
        }
        return nearbyViewModel.errorMessage
    }

    private struct PollRoute: Hashable {
        let caprice: Caprice
        let authorUsername: String?
    }

    private struct PhotoRoute: Identifiable {
        let id: String
        let imageURL: String
    }

    private enum FeedSheetRoute: Identifiable {
        case generalAuthor(UserProfile)
        case comments(CapriceFeedItem)
        case report(CapriceFeedItem)

        var id: String {
            switch self {
            case .generalAuthor(let profile): "author-\(profile.id)"
            case .comments(let item): "comments-\(item.id)"
            case .report(let item): "report-\(item.id)"
            }
        }
    }

    private enum Style {
        static let background = AccessibilityPalette.color(AccessibilityPalette.feedBackground)
        static let card = AccessibilityPalette.color(AccessibilityPalette.feedCard)
        static let border = color(0x28282C)
        static let option = color(0x222225)
        static let lime = AccessibilityPalette.color(AccessibilityPalette.feedAccent)
        static let secondary = AccessibilityPalette.color(AccessibilityPalette.feedSecondaryText)
        static let closedBadge = color(0x2A2A2E)
        static let photoBackground = color(0x121214)

        private static func color(_ hex: UInt32) -> Color {
            Color(
                red: Double((hex >> 16) & 0xFF) / 255,
                green: Double((hex >> 8) & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255
            )
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if selectedFeed == .friends,
                       viewModel.shouldShowLocationPermissionBanner,
                       !isLocationBannerDismissed {
                        friendsLocationPermissionBanner
                    }

                    if visibleItems.isEmpty {
                        Group {
                            if selectedFeed == .friends {
                                emptyFriendsFeedContent
                            } else {
                                emptyNearbyFeedContent
                            }
                        }
                        .frame(
                            maxWidth: .infinity,
                            minHeight: max(0, geometry.size.height - 16)
                        )
                    } else {
                        if let errorMessage = feedErrorMessage {
                            errorBanner(errorMessage)
                        }

                        if selectedFeed == .nearby {
                            ForEach(nearbyItems) { item in
                                pagedFeedCard(item)
                            }

                            if !distantNearbyItems.isEmpty {
                                nearbySectionHeader("Caprichos lejos de ti")

                                ForEach(distantNearbyItems) { item in
                                    pagedFeedCard(item)
                                }
                            }

                            if nearbyViewModel.isLoadingNextPage {
                                ProgressView()
                                    .tint(Style.lime)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 18)
                                    .accessibilityLabel("Cargando más caprichos")
                            }
                        } else {
                            ForEach(visibleItems) { item in
                                pagedFeedCard(item)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .scrollBounceBehavior(.always, axes: .vertical)
            .refreshable {
                await refreshSelectedFeed()
            }
        }
        .background(Style.background.ignoresSafeArea())
        .foregroundStyle(.white)
        .tint(Style.lime)
        .safeAreaInset(edge: .top, spacing: 0) {
            feedHeader
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(item: $selectedPhoto) { photo in
            FullScreenImageViewer(capriceID: photo.id, imageURL: photo.imageURL)
        }
        .navigationDestination(item: $selectedFriendID) { userID in
            FriendProfileView(userID: userID)
                .id(userID)
        }
        .sheet(item: $selectedSheet) { route in
            Group {
                switch route {
                case .generalAuthor(let profile):
                    GeneralAuthorProfileSheet(profile: profile)
                case .comments(let item):
                    FeedCommentsPreviewSheet(item: item)
                case .report(let item):
                    CapriceReportSheet(
                        caprice: item.caprice,
                        authorUsername: item.author.username,
                        reporterUserID: viewModel.currentUserID ?? "",
                        onSubmit: { caprice, reason, details in
                            await viewModel.reportCaprice(caprice, reason: reason, details: details)
                        },
                        onReported: {
                            viewModel.removeReportedCapriceLocally(item.id)
                            nearbyViewModel.removeReportedCapriceLocally(item.id)
                            selectedPoll = nil
                        },
                        onBlockAuthor: {
                            await friendships.blockUser(item.author)
                        }
                    )
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(ProfileStyle.background)
        }
        .navigationDestination(item: $selectedPoll) { route in
            ActivePollView(
                caprice: route.caprice,
                authorUsername: route.authorUsername,
                onOpenOwnProfile: onOpenProfile,
                onOpenGeneralAuthorProfile: {
                    if let selectedPollAuthor {
                        openAuthorProfile(selectedPollAuthor)
                    }
                },
                onReportCaprice: {
                    guard let author = selectedPollAuthor,
                          author.id != viewModel.currentUserID else { return }
                    selectedSheet = .report(CapriceFeedItem(caprice: route.caprice, author: author))
                },
                onCapriceUpdated: { updated in
                    viewModel.updateCapriceLocally(updated)
                    nearbyViewModel.updateCapriceLocally(updated)
                },
                onCapriceDeleted: { capriceID in
                    viewModel.removeCapriceLocally(capriceID)
                    nearbyViewModel.removeCapriceLocally(capriceID)
                }
            )
        }
        .onChange(of: friendships.friends.map { $0.id }) { _, friendIDs in
            if let selectedFriendID, !friendIDs.contains(selectedFriendID) {
                self.selectedFriendID = nil
            }
        }
        .onChange(of: friendships.blockedUserIDs) { _, blockedUserIDs in
            viewModel.removeItems(byAuthorIDs: blockedUserIDs)
            nearbyViewModel.excludeAuthors(blockedUserIDs)
        }
        .task(id: nearbyLoadID) {
            let loadID = nearbyLoadID
            guard loadID.feed == .nearby else { return }
            nearbyViewModel.excludeAuthors(Set(loadID.blockedIDs))
            await nearbyViewModel.loadIfNeeded(
                userID: loadID.userID,
                friendIDs: loadID.friendIDs
            )
        }
        .onChange(of: selectedFeed) { _, feed in
            guard feed == .friends else { return }
            Task { await viewModel.refreshFriendsLocationOnForeground() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .capriceWasReported)) { notification in
            guard let reporterUserID = notification.userInfo?["reporterUserID"] as? String,
                  reporterUserID == viewModel.currentUserID,
                  let capriceID = notification.userInfo?["capriceID"] as? String else { return }
            viewModel.removeReportedCapriceLocally(capriceID)
            nearbyViewModel.removeReportedCapriceLocally(capriceID)
        }
    }

    private var friendsLocationPermissionBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "location.fill")
                .foregroundStyle(Style.lime)
                .frame(width: 34, height: 34)
                .background(Style.closedBadge, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text("Activa la ubicación aproximada")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Text("Verás a qué distancia están los caprichos de tus amigos.")
                    .font(.caption)
                    .foregroundStyle(Style.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                if viewModel.locationAuthorizationStatus == .denied {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        openURL(settingsURL)
                    }
                } else {
                    Task { await viewModel.requestFriendsLocationPermission() }
                }
            } label: {
                Text(viewModel.locationAuthorizationStatus == .denied ? "Ajustes" : "Activar")
                    .font(.caption.bold())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Style.lime, in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                isLocationBannerDismissed = true
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.bold())
                    .foregroundStyle(Style.secondary)
                    .frame(width: 24, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar aviso de ubicación")
        }
        .padding(12)
        .background(Style.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Style.border, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }

    private var feedHeader: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                OwnCapriceAvatarButton(
                    viewModel: ownCapriceViewModel,
                    onOpenCaprice: { caprice in
                        selectedPollAuthor = nil
                        selectedPoll = PollRoute(
                            caprice: caprice,
                            authorUsername: nil
                        )
                    },
                    onOpenProfile: onOpenProfile
                )
                .frame(width: 46)

                Text("Caprichómetro")
                    .font(.system(size: 22, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)

                friendsButton
                    .frame(width: 46)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 12)

            if let message = ownCapriceViewModel.errorMessage {
                HStack(spacing: 8) {
                    Text(AppLanguage.localized(message))
                        .font(.caption)
                        .foregroundStyle(Style.secondary)
                    Button("Reintentar", action: onRetryOwnCaprice)
                        .font(.caption.bold())
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }

            feedSelector
                .padding(.horizontal, 20)
                .padding(.bottom, 12)

            if isFeedLoading && !visibleItems.isEmpty {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(Style.lime)
                    .frame(height: 2)
            }
        }
        .background(Style.background)
    }

    private var feedSelector: some View {
        HStack(spacing: 4) {
            feedTab("Amigos", selection: .friends)
            feedTab("General", selection: .nearby)
        }
        .padding(4)
        .background(Style.card, in: Capsule())
        .overlay { Capsule().strokeBorder(Style.border, lineWidth: 1) }
    }

    private func pagedFeedCard(_ item: CapriceFeedItem) -> some View {
        feedCard(item)
            .onAppear {
                if selectedFeed == .friends {
                    viewModel.loadNextPageIfNeeded(appearingCapriceID: item.id)
                } else {
                    nearbyViewModel.loadNextPageIfNeeded(appearingCapriceID: item.id)
                }
            }
    }

    private func feedTab(_ title: String, selection: CapriceFeedSelection) -> some View {
        let isSelected = selectedFeed == selection
        return Button {
            selectedFeed = selection
        } label: {
            Text(AppLanguage.localized(title))
                .font(.subheadline.bold())
                .foregroundStyle(isSelected ? .black : Style.secondary)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(isSelected ? Style.lime : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppLanguage.localized(title))
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibleHitTarget()
    }

    private var friendsButton: some View {
        let count = friendships.requests.count
        return Button(action: onSearchFriends) {
            Image(systemName: "person.2")
                .font(.system(size: 18))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Style.card, in: Circle())
                .overlay {
                    Circle().strokeBorder(Style.border, lineWidth: 1)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text("\(count)")
                            .font(.caption2.bold())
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
        .accessibleHitTarget()
        .accessibilityValue(
            count == 1 ? "1 solicitud pendiente" : "\(count) solicitudes pendientes"
        )
    }

    @ViewBuilder
    private var emptyFriendsFeedContent: some View {
        if isFeedLoading {
            VStack(spacing: 14) {
                ProgressView()
                    .tint(Style.lime)
                Text("Cargando dudas de tus amigos…")
                    .font(.subheadline)
                    .foregroundStyle(Style.secondary)
            }
        } else if let errorMessage = feedErrorMessage {
            VStack(spacing: 12) {
                Text("No se pudo cargar el feed")
                    .font(.headline)
                Text(AppLanguage.localized(errorMessage))
                    .font(.subheadline)
                    .foregroundStyle(Style.secondary)
                    .multilineTextAlignment(.center)
                refreshButton("Reintentar", filled: true)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 16)
        } else {
            VStack(spacing: 0) {
                Text("Nada por aquí todavía")
                    .font(.title3.bold())
                Text("Cuando tus amigos publiquen una compra o un plan, aparecerán aquí sus dudas más recientes.")
                    .font(.subheadline)
                    .foregroundStyle(Style.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)

                HStack(spacing: 12) {
                    refreshButton("Actualizar", filled: false)
                    Button("Buscar amigos", action: onSearchFriends)
                        .font(.subheadline.bold())
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Style.lime, in: RoundedRectangle(cornerRadius: 12))
                        .buttonStyle(.plain)
                }
                .padding(.top, 22)
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private var emptyNearbyFeedContent: some View {
        if nearbyViewModel.isLoading {
            VStack(spacing: 14) {
                ProgressView().tint(Style.lime)
                Text("Ordenando caprichos por distancia…")
                    .font(.subheadline)
                    .foregroundStyle(Style.secondary)
            }
        } else if let errorMessage = nearbyViewModel.errorMessage {
            VStack(spacing: 12) {
                Text(nearbyViewModel.needsLocationSettings
                     ? "Necesitamos tu ubicación aproximada"
                     : "No se pudo cargar General")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(AppLanguage.localized(errorMessage))
                    .font(.subheadline)
                    .foregroundStyle(Style.secondary)
                    .multilineTextAlignment(.center)
                if nearbyViewModel.needsLocationSettings {
                    Button("Abrir Ajustes") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Style.lime, in: RoundedRectangle(cornerRadius: 12))
                } else {
                    refreshButton("Reintentar", filled: true)
                }
            }
            .padding(.horizontal, 16)
        } else {
            VStack(spacing: 0) {
                Image(systemName: "location.magnifyingglass")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Style.lime)
                    .frame(width: 68, height: 68)
                    .background(Style.card, in: Circle())
                    .overlay { Circle().strokeBorder(Style.border, lineWidth: 1) }
                    .accessibilityHidden(true)

                Text("Aún no hay caprichos en General")
                    .font(.title3.bold())
                    .padding(.top, 18)
                Text("Cuando alguien comparta un capricho públicamente, aparecerá aquí ordenado por distancia.")
                    .font(.subheadline)
                    .foregroundStyle(Style.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
                refreshButton("Actualizar", filled: false).padding(.top, 22)
            }
            .padding(.horizontal, 16)
        }
    }

    private func nearbySectionHeader(_ title: String) -> some View {
        Text(AppLanguage.localized(title))
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func refreshButton(_ title: String, filled: Bool) -> some View {
        Button {
            refreshFeed()
        } label: {
            Text(AppLanguage.localized(title))
                .font(.subheadline.bold())
                .foregroundStyle(filled ? .black : .white)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    filled ? Style.lime : .clear,
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .overlay {
                    if !filled {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Style.border, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(isFeedLoading)
    }

    private func errorBanner(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(AppLanguage.localized(message))
                .font(.subheadline)
                .foregroundStyle(.red)
            refreshButton("Reintentar", filled: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Style.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(Style.border, lineWidth: 1)
        }
    }

    private func feedCard(_ item: CapriceFeedItem) -> some View {
        let publicationDate = Date(
            timeIntervalSince1970: Double(item.caprice.timestamp) / 1_000
        )
        let closingDate = Date(
            timeIntervalSince1970: Double(item.caprice.expirationTimestamp) / 1_000
        )

        return TimelineView(.periodic(from: publicationDate, by: 60)) { context in
            feedCardContent(item, now: context.date)
                .task(id: context.date >= closingDate) {
                    guard context.date >= closingDate else { return }
                    await pollResultViewModel.loadIfNeeded(
                        for: item.caprice,
                        at: context.date
                    )
                }
        }
    }

    private func feedCardContent(_ item: CapriceFeedItem, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            cardHeader(item, now: now)
                .padding(.bottom, 2)

            Button {
                openPoll(item)
            } label: {
                Text(item.caprice.question)
                    .font(.system(size: 21, weight: .bold))
                    .lineSpacing(1)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Abrir capricho: \(item.caprice.question)")
            .accessibilityHint("Abrir capricho")

            if item.caprice.hasImage {
                ZStack(alignment: .bottomTrailing) {
                    photoButton(item)
                    if let price = item.caprice.price {
                        CapricePriceLabel(price: price)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Style.card.opacity(0.96), in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(Style.border, lineWidth: 1)
                            }
                            .padding(12)
                            .allowsHitTesting(false)
                    }
                }
            } else if let price = item.caprice.price {
                CapricePriceLabel(price: price)
                    .padding(.top, 2)
            }

            pollOptions(item, now: now)

            FeedCommentPreviewButton(capriceID: item.id) {
                selectedSheet = .comments(item)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background {
            // The background opens the poll without nesting the photo/profile buttons.
            Button {
                openPoll(item)
            } label: {
                RoundedRectangle(cornerRadius: 20)
                    .fill(Style.card)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Style.border, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func pollOptions(_ item: CapriceFeedItem, now: Date) -> some View {
        let isClosed = now >= Date(
            timeIntervalSince1970: Double(item.caprice.expirationTimestamp) / 1_000
        )

        if isClosed, let result = pollResultViewModel.results[item.caprice.id] {
            Button {
                openPoll(item)
            } label: {
                VStack(spacing: 8) {
                    resultOptionPill(
                        text: item.caprice.answer1,
                        option: 1,
                        result: result
                    )
                    resultOptionPill(
                        text: item.caprice.answer2,
                        option: 2,
                        result: result
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Abrir resultado del capricho")
        } else {
            VStack(spacing: 8) {
                Button {
                    openPoll(item)
                } label: {
                    VStack(spacing: 8) {
                        optionPill(text: item.caprice.answer1)
                        optionPill(text: item.caprice.answer2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Abrir capricho")

                if isClosed {
                    if pollResultViewModel.loadingCapriceIDs.contains(item.caprice.id) {
                        ProgressView("Cargando resultado…")
                            .font(.caption)
                            .tint(Style.lime)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if let message = pollResultViewModel.errorMessages[item.caprice.id] {
                        HStack(spacing: 8) {
                            Text(AppLanguage.localized(message))
                                .font(.caption)
                                .foregroundStyle(Style.secondary)
                            Button("Reintentar") {
                                Task { await pollResultViewModel.retry(for: item.caprice) }
                            }
                            .font(.caption.bold())
                            .foregroundStyle(Style.lime)
                        }
                    }
                }
            }
        }
    }

    private func resultOptionPill(
        text: String,
        option: Int,
        result: FeedPollResult
    ) -> some View {
        let isWinner = result.winningOption == option
        let voteCount = result.verdict.summary.count(for: option)
        let percentage = Int(result.verdict.summary.percentage(for: option).rounded())
        let outcomeDescription: String
        switch result.verdict.outcome {
        case let .winner(winningOption):
            outcomeDescription = winningOption == option ? ", ganadora" : ""
        case .tie:
            outcomeDescription = ", empate"
        case .noVotes:
            outcomeDescription = ", sin votos"
        }

        return HStack(spacing: 10) {
            if isWinner {
                Image(systemName: "trophy.fill")
                    .font(.caption2)
                    .foregroundStyle(Style.lime)
                    .accessibilityHidden(true)
            }

            Text(text)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            voterAvatars(result.voters(for: option), totalCount: voteCount)

            Text("\(percentage)%")
                .font(.subheadline.bold())
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: 48, alignment: .trailing)
                .foregroundStyle(isWinner ? Style.lime : Style.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            isWinner ? Style.lime.opacity(0.12) : Style.option,
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isWinner ? Style.lime.opacity(0.7) : Style.border, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(text), \(percentage) por ciento\(outcomeDescription)"
        )
    }

    @ViewBuilder
    private func voterAvatars(
        _ voters: [UserProfile],
        totalCount: Int
    ) -> some View {
        if totalCount > 0 {
            HStack(spacing: -7) {
                ForEach(voters) { voter in
                    UserAvatarView(
                        userID: voter.id,
                        username: voter.username,
                        photoURL: "",
                        size: 24
                    )
                    .overlay {
                        Circle().strokeBorder(Style.card, lineWidth: 2)
                    }
                }

                if totalCount > voters.count {
                    Text("+\(totalCount - voters.count)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Style.closedBadge, in: Circle())
                        .overlay {
                            Circle().strokeBorder(Style.card, lineWidth: 2)
                        }
                }
            }
            .fixedSize()
            .accessibilityLabel(
                voters.isEmpty
                    ? "Votaron \(totalCount) personas"
                    : "Perfiles de algunos votantes de esta opción"
            )
        }
    }

    private func cardHeader(_ item: CapriceFeedItem, now: Date) -> some View {
        let caprice = item.caprice
        let closingDate = Date(timeIntervalSince1970: Double(caprice.expirationTimestamp) / 1_000)
        let isActive = closingDate > now
        let distance = (selectedFeed == .nearby || selectedFeed == .friends)
            ? item.approximateDistanceMeters
            : nil

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                if item.canOpenAuthorProfile {
                    Button {
                        openAuthorProfile(item.author)
                    } label: {
                        nearbyAuthorAvatar(item.author)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ver perfil de @\(item.author.username)")
                    .accessibleHitTarget()
                } else {
                    nearbyAuthorAvatar(item.author)
                }

                VStack(alignment: .leading, spacing: 3) {
                    if item.canOpenAuthorProfile {
                        Button {
                            openAuthorProfile(item.author)
                        } label: {
                            authorUsername(item.author.username)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ver perfil de @\(item.author.username)")
                        .accessibleHitTarget()
                    } else {
                        authorUsername(item.author.username)
                    }
                    Text(AppLanguage.localized(caprice.type))
                        .font(.caption)
                        .foregroundStyle(Style.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                if let distance {
                    Button {
                        openPoll(item)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "mappin.and.ellipse")
                                .accessibilityHidden(true)
                            Text(NearbyCellGrid.approximateDistanceLabel(distance))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .font(.caption.bold())
                        .foregroundStyle(Style.lime)
                        .frame(maxWidth: .infinity, minHeight: AccessibilityAudit.minimumHitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Abrir capricho")
                    .accessibleHitTarget()
                }

                Button {
                    openPoll(item)
                } label: {
                    Text(CapriceFeedFormatting.pollStatus(closingAt: closingDate, now: now))
                        .font(.caption2.bold())
                        .foregroundStyle(isActive ? Style.lime : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            isActive ? Style.lime.opacity(0.16) : Style.closedBadge,
                            in: Capsule()
                        )
                        .overlay {
                            Capsule().strokeBorder(isActive ? Style.lime : Style.border, lineWidth: 1)
                        }
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .accessibilityHint("Abrir capricho")
                .accessibleHitTarget()

                if item.author.id != viewModel.currentUserID {
                    Menu {
                        Button(role: .destructive) {
                            selectedSheet = .report(item)
                        } label: {
                            Label("Denunciar publicación", systemImage: "flag")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Style.secondary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Más opciones de la publicación")
                    .accessibleHitTarget()
                }
            }
        }
    }

    private func openAuthorProfile(_ author: UserProfile) {
        guard selectedFeed == .nearby else {
            selectedFriendID = author.id
            return
        }

        if friendships.friends.contains(where: { $0.id == author.id }) {
            selectedFriendID = author.id
        } else {
            selectedSheet = .generalAuthor(author)
        }
    }

    private func nearbyAuthorAvatar(_ author: UserProfile) -> some View {
        UserAvatarView(
            userID: author.id,
            username: author.username,
            photoURL: "",
            size: 38
        )
    }

    private func authorUsername(_ username: String) -> some View {
        Text("@\(username)")
            .font(.subheadline.bold())
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
    }

    private func photoButton(_ item: CapriceFeedItem) -> some View {
        Button {
            selectedPhoto = PhotoRoute(id: item.caprice.id, imageURL: item.caprice.imageURL)
        } label: {
            CapriceImageView(capriceID: item.caprice.id, imageURL: item.caprice.imageURL, contentMode: .fill)
                .frame(maxWidth: .infinity)
                .frame(height: 250)
                .background(Style.photoBackground)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Abrir foto del capricho")
    }

    private func optionPill(text: String) -> some View {
        HStack(spacing: 10) {
            Text(text)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Style.option, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Style.border, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private func refreshFeed() {
        Task {
            await refreshSelectedFeed()
        }
    }

    @MainActor
    private func refreshSelectedFeed() async {
        if selectedFeed == .friends {
            if !friendships.hasLoadedFriends || friendships.errorMessage != nil {
                friendships.restartObserving()
            } else {
                await viewModel.load()
            }
        } else {
            await nearbyViewModel.load(
                userID: viewModel.currentUserID,
                friendIDs: friendships.friends.map(\.id)
            )
        }
    }

    private func openPoll(_ item: CapriceFeedItem) {
        selectedPollAuthor = item.author
        selectedPoll = PollRoute(
            caprice: item.caprice,
            authorUsername: item.author.username
        )
    }
}
