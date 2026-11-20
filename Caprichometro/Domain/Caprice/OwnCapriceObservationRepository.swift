@MainActor
protocol OwnCapriceObservationRepository: AnyObject {
    func observeCaprices(userID: String) -> AsyncThrowingStream<[Caprice], Error>
}
