@MainActor
struct ObserveFriendCapricesUseCase {
    private let repository: any CapriceObservationRepository

    init(repository: any CapriceObservationRepository) {
        self.repository = repository
    }

    func observeAllUpdates(
        friendID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[FriendCapriceUpdate], Error> {
        repository.observeFriendUpdates(userID: friendID, since: timestamp)
    }
}
