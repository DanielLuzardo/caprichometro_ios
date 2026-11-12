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

    init(
        loadFriendsUseCase: LoadIncomingFriendRequestsUseCase,
        getCapricesUseCase: GetCapricesUseCase
    ) {
        self.loadFriendsUseCase = loadFriendsUseCase
        self.getCapricesUseCase = getCapricesUseCase
    }

    func execute(
        userID: String,
        limit: Int
    ) async throws -> [CapriceFeedItem] {
        guard limit > 0 else {
            return []
        }

        let friends = try await loadFriendsUseCase.friends(
            for: userID
        )

        let getCaprices = getCapricesUseCase
        let feedItems = try await withThrowingTaskGroup(of: [CapriceFeedItem].self) { group in
            var pendingFriends = friends.makeIterator()

            // Varias peticiones en vuelo, con un máximo para no descargar todas las fotos a la vez.
            func addRequest(for friend: UserProfile) {
                group.addTask { @MainActor in
                    try Task.checkCancellation()
                    let caprices = try await getCaprices.execute(userID: friend.id, limit: limit)
                    try Task.checkCancellation()
                    return caprices
                        .filter { $0.isVisible(to: userID) }
                        .map { CapriceFeedItem(caprice: $0, author: friend) }
                }
            }

            for _ in 0..<min(4, friends.count) {
                if let friend = pendingFriends.next() { addRequest(for: friend) }
            }

            var items: [CapriceFeedItem] = []
            for try await friendItems in group {
                try Task.checkCancellation()
                items.append(contentsOf: friendItems)
                if let friend = pendingFriends.next() { addRequest(for: friend) }
            }
            return items
        }

        try Task.checkCancellation()
        let sortedItems = feedItems.sorted {
            if $0.caprice.timestamp != $1.caprice.timestamp {
                return $0.caprice.timestamp > $1.caprice.timestamp
            }
            return $0.id < $1.id
        }
        return Array(sortedItems.prefix(limit))
    }
}
