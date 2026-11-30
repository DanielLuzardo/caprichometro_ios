enum FriendCapriceUpdate: Sendable {
    case newCaprice(Caprice)
    case finalDecision(Caprice)
}

@MainActor
protocol CapriceObservationRepository: AnyObject {
    func observeFriendUpdates(
        userID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[FriendCapriceUpdate], Error>
}
