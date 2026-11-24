import FirebaseFirestore

@MainActor
final class FirestoreOwnCapriceObservationRepository: OwnCapriceObservationRepository {
    private let database: Firestore

    init(database: Firestore) {
        self.database = database
    }

    func observeCaprices(userID: String) -> AsyncThrowingStream<[Caprice], Error> {
        let query = database.collection("caprices")
            .whereField("userId", isEqualTo: userID)

        return AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task { @MainActor in
                do {
                    for try await snapshot in query.snapshots {
                        try Task.checkCancellation()
                        let caprices = snapshot.documents.compactMap { document -> Caprice? in
                            FirestoreCapriceDecoder.decode(
                                id: document.documentID,
                                data: document.data(),
                                requireValidTimestamp: true,
                                expectedUserID: userID,
                                requireNonEmptyQuestion: true
                            )
                        }
                        // An empty snapshot also matters: a deleted caprice removes its ring.
                        continuation.yield(caprices)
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
}
