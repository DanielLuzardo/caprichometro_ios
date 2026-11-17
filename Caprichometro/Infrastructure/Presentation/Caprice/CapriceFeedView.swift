//
//  CapriceFeedView.swift
//  Caprichometro
//
//  Created by Danii on 02/11/2026.
//


import Foundation
import SwiftUI
import UIKit

struct CapriceFeedView: View {
    let viewModel: CapriceFeedViewModel
    let nearbyViewModel: NearbyCapriceFeedViewModel
    let onSearchFriends: () -> Void
    @State private var pollResultViewModel: FeedPollResultViewModel
    @Environment(FriendRequestsViewModel.self) private var friendships
    @State private var selectedFriendID: String?
    @State private var selectedPoll: PollRoute?
    @State private var selectedPhoto: PhotoRoute?
    @State private var selectedFeed: FeedSelection = .friends
    @Environment(\.openURL) private var openURL

    init(
        viewModel: CapriceFeedViewModel,
        nearbyViewModel: NearbyCapriceFeedViewModel,
        onSearchFriends: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.nearbyViewModel = nearbyViewModel
        self.onSearchFriends = onSearchFriends
        _pollResultViewModel = State(
            initialValue: CapriceComposition.makeFeedPollResultViewModel()
        )
    }

    private enum FeedSelection: Hashable {
        case friends
        case nearby
    }

    private struct FeedLoadID: Hashable {
        let userID: String?
        let friendIDs: [String]
    }

    private struct NearbyLoadID: Hashable {
        let userID: String?
        let feed: FeedSelection
        let friendIDs: [String]
    }

    private var nearbyLoadID: NearbyLoadID {
        NearbyLoadID(
            userID: viewModel.currentUserID,
            feed: selectedFeed,
            friendIDs: friendships.friends.map(\.id).sorted()
        )
    }

    private var feedLoadID: FeedLoadID {
        FeedLoadID(userID: viewModel.currentUserID, friendIDs: friendships.friends.map(\.id).sorted())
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
            ? (viewModel.isLoading || viewModel.isRevealingItems)
            : (nearbyViewModel.isLoading || nearbyViewModel.isRevealingItems)
    }

    private var canLoadMoreItems: Bool {
        selectedFeed == .friends ? viewModel.canLoadMore : nearbyViewModel.canLoadMore
    }

    private var nextPageCount: Int {
        selectedFeed == .friends ? viewModel.nextPageCount : nearbyViewModel.nextPageCount
    }

    private var feedErrorMessage: String? {
        selectedFeed == .friends ? viewModel.errorMessage : nearbyViewModel.errorMessage
    }

    private struct PollRoute: Hashable {
        let caprice: Caprice
        let authorUsername: String
    }

    private struct PhotoRoute: Identifiable {
        let id: String
        let imageURL: String
    }


    private enum Style {
        static let background = color(0x0D0D0D)
        static let card = color(0x18181A)
        static let border = color(0x28282C)
        static let option = color(0x222225)
        static let lime = color(0xD4FF00)
        static let secondary = color(0x9E9EA4)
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
                                feedCard(item)
                            }

                            if !distantNearbyItems.isEmpty {
                                nearbySectionHeader("Caprichos lejos de ti")

                                ForEach(distantNearbyItems) { item in
                                    feedCard(item)
                                }
                            }
                            if !visibleItems.isEmpty && !isFeedLoading && canLoadMoreItems {
                                feedPaginationFooter
                            }
                        } else {
                            ForEach(visibleItems) { item in
                                feedCard(item)
                            }
                            if !visibleItems.isEmpty && !isFeedLoading && canLoadMoreItems {
                                feedPaginationFooter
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
            FullScreenImageViewer(imageURL: photo.imageURL)
        }
        .navigationDestination(item: $selectedFriendID) { userID in
            FriendProfileView(userID: userID)
                .id(userID)
        }
        .navigationDestination(item: $selectedPoll) { route in
            ActivePollView(
                caprice: route.caprice,
                authorUsername: route.authorUsername
            )
        }
        .onChange(of: friendships.friends.map { $0.id }) { _, friendIDs in
            if let selectedFriendID, !friendIDs.contains(selectedFriendID) {
                self.selectedFriendID = nil
            }
        }
        .task(id: feedLoadID) {
            await viewModel.loadIfNeeded(friendIDs: feedLoadID.friendIDs)
        }
        .task(id: nearbyLoadID) {
            let loadID = nearbyLoadID
            guard loadID.feed == .nearby else { return }
            await nearbyViewModel.loadIfNeeded(
                userID: loadID.userID,
                friendIDs: loadID.friendIDs
            )
        }
    }

    private var feedHeader: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Inicio")
                        .font(.system(size: 26, weight: .heavy))
                        .accessibilityAddTraits(.isHeader)
                    Text(selectedFeed == .friends
                         ? "Las dudas recientes de tus amigos"
                         : "Caprichos compartidos, de más cerca a más lejos")
                        .font(.footnote)
                        .foregroundStyle(Style.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    refreshFeed()
                } label: {
                    Group {
                        if isFeedLoading {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 20))
                        }
                    }
                    .foregroundStyle(Style.lime)
                    .frame(width: 40, height: 40)
                    .background(Style.card, in: Circle())
                    .overlay {
                        Circle().strokeBorder(Style.border, lineWidth: 1)
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isFeedLoading)
                .accessibilityLabel("Actualizar feed")

                friendsButton
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)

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

    private var feedPaginationFooter: some View {
        VStack(spacing: 10) {
            Button {
                if selectedFeed == .friends {
                    viewModel.loadMore()
                } else {
                    nearbyViewModel.loadMore()
                }
            } label: {
                Text("Cargar \(nextPageCount) más")
                    .font(.subheadline.bold())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Style.lime, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private func feedTab(_ title: String, selection: FeedSelection) -> some View {
        let isSelected = selectedFeed == selection
        return Button {
            selectedFeed = selection
        } label: {
            Text(title)
                .font(.subheadline.bold())
                .foregroundStyle(isSelected ? .black : Style.secondary)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(isSelected ? Style.lime : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                            .background(.red, in: Capsule())
                            .fixedSize()
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Buscar amigos")
        .accessibilityValue(
            count == 1 ? "1 solicitud pendiente" : "\(count) solicitudes pendientes"
        )
    }

    @ViewBuilder
    private var emptyFriendsFeedContent: some View {
        if viewModel.isLoading {
            VStack(spacing: 14) {
                ProgressView()
                    .tint(Style.lime)
                Text("Cargando dudas de tus amigos…")
                    .font(.subheadline)
                    .foregroundStyle(Style.secondary)
            }
        } else if let errorMessage = viewModel.errorMessage {
            VStack(spacing: 12) {
                Text("No se pudo cargar el feed")
                    .font(.headline)
                Text(errorMessage)
                    .font(.subheadline)
                    .foregroundStyle(Style.secondary)
                    .multilineTextAlignment(.center)
                refreshButton("Reintentar", filled: true)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 16)
        } else {
            VStack(spacing: 0) {
                Text("👀")
                    .font(.system(size: 30))
                    .frame(width: 68, height: 68)
                    .background(Style.card, in: Circle())
                    .overlay {
                        Circle().strokeBorder(Style.border, lineWidth: 1)
                    }
                    .accessibilityHidden(true)

                Text("Nada por aquí todavía")
                    .font(.title3.bold())
                    .padding(.top, 18)
                Text("Cuando tus amigos publiquen una compra o un plan, aparecerán aquí las 20 dudas más recientes.")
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
                Text(errorMessage)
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
        Text(title)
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
            Text(title)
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
            Text(message)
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
                    .font(.system(size: 18, weight: .bold))
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Abrir capricho")

            if let price = item.caprice.price {
                CapricePriceLabel(price: price)
            }

            if !item.caprice.imageURL.isEmpty {
                photoButton(item)
            }

            pollOptions(item, now: now)
        }
        .padding(16)
        .background {
            // The background opens the poll without nesting the photo/profile buttons.
            Button {
                openPoll(item)
            } label: {
                RoundedRectangle(cornerRadius: 18)
                    .fill(Style.card)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18)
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
            VStack(alignment: .leading, spacing: 8) {
                closedResultHeading(result, caprice: item.caprice)

                Button {
                    openPoll(item)
                } label: {
                    VStack(spacing: 8) {
                        resultOptionPill(
                            "A",
                            text: item.caprice.answer1,
                            option: 1,
                            result: result
                        )
                        resultOptionPill(
                            "B",
                            text: item.caprice.answer2,
                            option: 2,
                            result: result
                        )
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Abrir resultado del capricho")
            }
        } else {
            VStack(spacing: 8) {
                Button {
                    openPoll(item)
                } label: {
                    VStack(spacing: 8) {
                        optionPill("A", text: item.caprice.answer1)
                        optionPill("B", text: item.caprice.answer2)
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
                            Text(message)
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

    @ViewBuilder
    private func closedResultHeading(
        _ result: FeedPollResult,
        caprice: Caprice
    ) -> some View {
        switch result.verdict.outcome {
        case let .winner(option):
            let answer = option == 1 ? caprice.answer1 : caprice.answer2
            Label("Ganó «\(answer)»", systemImage: "trophy.fill")
                .font(.caption.bold())
                .foregroundStyle(Style.lime)
        case .tie:
            Text("Empate")
                .font(.caption.bold())
                .foregroundStyle(Style.secondary)
        case .noVotes:
            Text("Nadie votó esta vez")
                .font(.caption.bold())
                .foregroundStyle(Style.secondary)
        }
    }

    private func resultOptionPill(
        _ label: String,
        text: String,
        option: Int,
        result: FeedPollResult
    ) -> some View {
        let isWinner = result.winningOption == option
        let voteCount = result.verdict.summary.count(for: option)
        let percentage = Int(result.verdict.summary.percentage(for: option).rounded())

        return HStack(spacing: 10) {
            Text(label)
                .font(.caption2.bold())
                .foregroundStyle(isWinner ? .black : Style.lime)
                .frame(width: 22, height: 22)
                .background(isWinner ? Style.lime : Style.border, in: Circle())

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
            "Opción \(label), \(text), \(percentage) por ciento\(isWinner ? ", ganadora" : "")"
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
        let publicationDate = Date(timeIntervalSince1970: Double(caprice.timestamp) / 1_000)
        let closingDate = Date(timeIntervalSince1970: Double(caprice.expirationTimestamp) / 1_000)
        let isActive = closingDate > now
        let emoji = caprice.type.localizedCaseInsensitiveContains("compra") ? "🛍️" : "🎉"

        return HStack(spacing: 8) {
            HStack(spacing: 10) {
                if item.canOpenAuthorProfile {
                    Button {
                        selectedFriendID = item.author.id
                    } label: {
                        nearbyAuthorAvatar(item.author)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ver perfil de @\(item.author.username)")
                } else {
                    nearbyAuthorAvatar(item.author)
                }

                VStack(alignment: .leading, spacing: 3) {
                    if item.canOpenAuthorProfile {
                        Button {
                            selectedFriendID = item.author.id
                        } label: {
                            authorUsername(item.author.username)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Ver perfil de @\(item.author.username)")
                    } else {
                        authorUsername(item.author.username)
                    }

                    Button {
                        openPoll(item)
                    } label: {
                        Text("\(emoji) \(caprice.type) • \(timeAgo(from: publicationDate, to: now))")
                            .font(.caption)
                            .foregroundStyle(Style.secondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Abrir capricho")

                    if selectedFeed == .nearby,
                       let distance = item.approximateDistanceMeters {
                        HStack(spacing: 4) {
                            Image(systemName: "location.fill")
                                .accessibilityHidden(true)
                            Text(approximateDistanceLabel(distance))
                        }
                        .font(.caption2)
                        .foregroundStyle(Style.secondary)
                        .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                openPoll(item)
            } label: {
                Text(pollStatus(closingAt: closingDate, now: now))
                    .font(.caption2.bold())
                    .foregroundStyle(isActive ? Style.lime : Style.secondary)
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

    private func approximateDistanceLabel(_ meters: Double) -> String {
        guard meters >= 2_500 else { return "En tu zona" }
        let approximateKilometers = max(5, Int((meters / 5_000).rounded()) * 5)
        return "Aprox. \(approximateKilometers) km"
    }

    private func photoButton(_ item: CapriceFeedItem) -> some View {
        Button {
            selectedPhoto = PhotoRoute(id: item.caprice.id, imageURL: item.caprice.imageURL)
        } label: {
            CapriceImageView(imageURL: item.caprice.imageURL, contentMode: .fill)
                .frame(height: 200)
                .background(Style.photoBackground)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(.black.opacity(0.6), in: Circle())
                        .padding(8)
                        .accessibilityHidden(true)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ampliar foto del capricho")
    }

    private func optionPill(_ label: String, text: String) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption2.bold())
                .foregroundStyle(Style.lime)
                .frame(width: 22, height: 22)
                .background(Style.border, in: Circle())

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
            await viewModel.load()
        } else {
            await nearbyViewModel.load(
                userID: viewModel.currentUserID,
                friendIDs: friendships.friends.map(\.id)
            )
        }
    }

    private func openPoll(_ item: CapriceFeedItem) {
        selectedPoll = PollRoute(
            caprice: item.caprice,
            authorUsername: item.author.username
        )
    }

    private func pollStatus(closingAt date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds > 0 {
            let minutes = Int((seconds / 60).rounded(.up))
            return minutes == 1 ? "Queda 1 min" : "Quedan \(minutes) min"
        }

        let age = timeAgo(from: date, to: now)
        return age == "Ahora" ? "Cerró ahora" : "Cerró hace \(age)"
    }

    private func timeAgo(from date: Date, to now: Date) -> String {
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
