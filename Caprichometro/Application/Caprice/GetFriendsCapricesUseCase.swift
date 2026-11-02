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

        var feedItems: [CapriceFeedItem] = []

        for friend in friends {
            try Task.checkCancellation()

            let caprices = try await getCapricesUseCase.execute(
                userID: friend.id,
                limit: limit
            )

            let friendItems = caprices.map { caprice in
                CapriceFeedItem(
                    caprice: caprice,
                    author: friend
                )
            }

            feedItems.append(contentsOf: friendItems)
        }

        try Task.checkCancellation()

        let sortedItems = feedItems.sorted {
            $0.caprice.timestamp > $1.caprice.timestamp
        }

        return Array(sortedItems.prefix(limit))
    }
}