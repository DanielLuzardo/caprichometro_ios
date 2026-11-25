import Foundation

@MainActor
struct ObserveOwnActiveCapriceUseCase {
    private let repository: any OwnCapriceObservationRepository
    private let nowProvider: @MainActor () -> Date

    init(
        repository: any OwnCapriceObservationRepository,
        nowProvider: @escaping @MainActor () -> Date = { Date() }
    ) {
        self.repository = repository
        self.nowProvider = nowProvider
    }

    func execute(userID: String) -> AsyncThrowingStream<Caprice?, Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            guard !userID.isEmpty else {
                continuation.yield(nil)
                continuation.finish()
                return
            }
            let task = Task { @MainActor in
                do {
                    for try await caprices in repository.observeCaprices(userID: userID) {
                        try Task.checkCancellation()
                        continuation.yield(Self.latestActive(
                            in: caprices, for: userID, at: nowProvider()
                        ))
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func latestActive(
        in caprices: [Caprice], for userID: String, at date: Date
    ) -> Caprice? {
        let now = Int64(date.timeIntervalSince1970 * 1_000)
        return caprices.filter {
            !$0.id.isEmpty && $0.userID == userID
                && $0.timestamp > 0 && $0.timestamp <= now
                && $0.timestamp <= Int64.max - 300_000
                && $0.expirationTimestamp > now
        }.sorted {
            $0.timestamp != $1.timestamp
                ? $0.timestamp > $1.timestamp
                : $0.id < $1.id
        }.first
    }
}
