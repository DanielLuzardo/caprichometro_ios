@MainActor
struct ObserveFriendCapricesUseCase {
    private let repository: any CapriceObservationRepository

    init(repository: any CapriceObservationRepository) {
        self.repository = repository
    }

    func execute(
        friendID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[Caprice], Error> {
        repository.observeNewCaprices(userID: friendID, since: timestamp)
    }

    func observeFinalDecisions(
        friendID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[Caprice], Error> {
        repository.observeFinalDecisions(userID: friendID, since: timestamp)
    }
}
