@MainActor
protocol CapriceObservationRepository: AnyObject {
    func observeNewCaprices(
        userID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[Caprice], Error>

    func observeFinalDecisions(
        userID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[Caprice], Error>
}
