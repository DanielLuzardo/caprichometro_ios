@MainActor
struct GetNotificationCapriceUseCase {
    private let repository: any CapriceDetailsRepository
    private let loadFriendsUseCase: LoadIncomingFriendRequestsUseCase

    init(
        repository: any CapriceDetailsRepository,
        loadFriendsUseCase: LoadIncomingFriendRequestsUseCase
    ) {
        self.repository = repository
        self.loadFriendsUseCase = loadFriendsUseCase
    }

    func execute(capriceID: String, userID: String) async throws -> CapriceDetails {
        try Task.checkCancellation()
        guard !capriceID.isEmpty, !capriceID.contains("/"), !userID.isEmpty else {
            throw CapriceDetailsError.unavailable
        }
        guard let caprice = try await repository.getCaprice(id: capriceID) else {
            throw CapriceDetailsError.notFound
        }
        try Task.checkCancellation()

        if caprice.userID == userID {
            return CapriceDetails(caprice: caprice, authorUsername: nil)
        }

        let friends = try await loadFriendsUseCase.friends(for: userID)
        try Task.checkCancellation()
        guard let author = friends.first(where: { $0.id == caprice.userID }) else {
            throw CapriceDetailsError.unavailable
        }
        guard caprice.isVisibleInFriendsFeed(to: userID) else {
            throw CapriceDetailsError.unavailable
        }
        return CapriceDetails(caprice: caprice, authorUsername: author.username)
    }
}
