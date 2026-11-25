//
//  GetFriendsCapricesUseCase.swift
//  Caprichometro
//
//  Created by Danii on 02/11/2026.
//

@MainActor
struct GetFriendsCapricesUseCase {
    private let loadFriendsUseCase: LoadIncomingFriendRequestsUseCase
    private let getCapricesUseCase: GetCapricesUseCase
    private let cachedGetCapricesUseCase: GetCapricesUseCase?

    init(
        loadFriendsUseCase: LoadIncomingFriendRequestsUseCase,
        getCapricesUseCase: GetCapricesUseCase,
        cachedGetCapricesUseCase: GetCapricesUseCase? = nil
    ) {
        self.loadFriendsUseCase = loadFriendsUseCase
        self.getCapricesUseCase = getCapricesUseCase
        self.cachedGetCapricesUseCase = cachedGetCapricesUseCase
    }

    func execute(
        userID: String,
        limit: Int
    ) async throws -> [CapriceFeedItem] {
        guard limit > 0 else { return [] }
        let friends = try await loadFriendsUseCase.friends(for: userID)
        return try await execute(
            userID: userID,
            friends: friends,
            limit: limit
        )
    }

    func execute(
        userID: String,
        friends: [UserProfile],
        limit: Int
    ) async throws -> [CapriceFeedItem] {
        guard limit > 0 else { return [] }

        return try await fetchFeedItems(
            friends: friends,
            viewerID: userID,
            limit: limit,
            using: getCapricesUseCase
        )
    }

    func observeProgressiveFeed(
        userID: String,
        limit: Int,
        onUpdate: @escaping @MainActor ([CapriceFeedItem], Bool) async -> Void
    ) async throws {
        guard limit > 0 else {
            await onUpdate([], true)
            return
        }

        let friends = try await loadFriendsUseCase.friends(for: userID)
        try await observeProgressiveFeed(
            userID: userID,
            friends: friends,
            limit: limit,
            onUpdate: onUpdate
        )
    }

    func observeProgressiveFeed(
        userID: String,
        friends: [UserProfile],
        limit: Int,
        onUpdate: @escaping @MainActor ([CapriceFeedItem], Bool) async -> Void
    ) async throws {
        guard limit > 0 else {
            await onUpdate([], true)
            return
        }

        if let cachedGetCapricesUseCase {
            _ = try? await fetchFeedItems(
                friends: friends,
                viewerID: userID,
                limit: limit,
                using: cachedGetCapricesUseCase,
                onPartialUpdate: { cachedItems in
                    await onUpdate(cachedItems, false)
                }
            )
        }

        let serverItems = try await fetchFeedItems(
            friends: friends,
            viewerID: userID,
            limit: limit,
            using: getCapricesUseCase,
            onPartialUpdate: { serverItems in
                await onUpdate(serverItems, false)
            }
        )
        try Task.checkCancellation()
        await onUpdate(serverItems, true)
    }

    private func fetchFeedItems(
        friends: [UserProfile],
        viewerID: String,
        limit: Int,
        using getCapricesUseCase: GetCapricesUseCase,
        onPartialUpdate: (@MainActor ([CapriceFeedItem]) async -> Void)? = nil
    ) async throws -> [CapriceFeedItem] {
        let perFriendLimit = min(limit, 100)
        let getCaprices = getCapricesUseCase
        let friendBatches = stride(from: 0, to: friends.count, by: 30).map { lowerBound in
            Array(friends[lowerBound..<min(lowerBound + 30, friends.count)])
        }
        let feedItems = try await withThrowingTaskGroup(of: [CapriceFeedItem].self) { group in
            var pendingBatches = friendBatches.makeIterator()

            func addRequest(for friendBatch: [UserProfile]) {
                group.addTask { @MainActor in
                    try Task.checkCancellation()
                    let caprices = try await getCaprices.execute(
                        userIDs: friendBatch.map(\.id),
                        limitPerUser: perFriendLimit
                    )
                    try Task.checkCancellation()
                    return caprices
                        .filter { $0.isVisibleInFriendsFeed(to: viewerID) }
                        .compactMap { caprice in
                            guard let author = friendBatch.first(where: { $0.id == caprice.userID }) else {
                                return nil
                            }
                            return CapriceFeedItem(caprice: caprice, author: author)
                        }
                }
            }

            for _ in 0..<min(8, friendBatches.count) {
                if let friendBatch = pendingBatches.next() { addRequest(for: friendBatch) }
            }

            var items: [CapriceFeedItem] = []
            for try await friendItems in group {
                try Task.checkCancellation()
                items.append(contentsOf: friendItems)
                if !friendItems.isEmpty, let onPartialUpdate {
                    await onPartialUpdate(sortedFeedItems(items, limit: limit))
                }
                if let friendBatch = pendingBatches.next() { addRequest(for: friendBatch) }
            }
            return items
        }

        try Task.checkCancellation()
        return sortedFeedItems(feedItems, limit: limit)
    }

    private func sortedFeedItems(
        _ feedItems: [CapriceFeedItem],
        limit: Int
    ) -> [CapriceFeedItem] {
        let sortedItems = feedItems.sorted {
            if $0.caprice.timestamp != $1.caprice.timestamp {
                return $0.caprice.timestamp > $1.caprice.timestamp
            }
            return $0.id < $1.id
        }
        return Array(sortedItems.prefix(limit))
    }
}
