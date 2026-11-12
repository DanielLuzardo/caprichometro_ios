import FirebaseFirestore

@MainActor
final class FirestoreCapriceObservationRepository: CapriceObservationRepository {
    private let database: Firestore

    init(database: Firestore) {
        self.database = database
    }

    func observeNewCaprices(
        userID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[Caprice], Error> {
        let query = database
            .collection("caprices")
            .whereField("userId", isEqualTo: userID)
            .whereField("timestamp", isGreaterThan: timestamp)
            .order(by: "timestamp", descending: true)

        return AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    for try await snapshot in query.snapshots {
                        try Task.checkCancellation()

                        let caprices = snapshot.documentChanges.compactMap {
                            change -> Caprice? in
                            guard change.type == .added else { return nil }

                            let document = change.document
                            let data = document.data()
                            guard
                                let authorID = data["userId"] as? String,
                                authorID == userID,
                                let type = data["type"] as? String,
                                let question = data["question"] as? String,
                                let answer1 = data["answer1"] as? String,
                                let answer2 = data["answer2"] as? String,
                                let createdAt = data["timestamp"] as? Int64,
                                createdAt > timestamp,
                                createdAt <= Int64.max - 300_000
                            else {
                                return nil
                            }
                            let rawVisibleToUserIDs = data["visibleToUserIds"]
                            let visibleToUserIDs = rawVisibleToUserIDs == nil
                                ? []
                                : (rawVisibleToUserIDs as? [String] ?? [authorID])

                            return Caprice(
                                id: document.documentID,
                                userID: authorID,
                                type: type,
                                question: question,
                                answer1: answer1,
                                answer2: answer2,
                                timestamp: createdAt,
                                imageURL: data["imageUrl"] as? String ?? "",
                                visibleToUserIDs: visibleToUserIDs
                            )
                        }

                        if !caprices.isEmpty {
                            continuation.yield(caprices)
                        }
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
