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
                            let data = document.data()
                            guard let authorID = data["userId"] as? String,
                                  authorID == userID,
                                  let type = data["type"] as? String,
                                  let question = data["question"] as? String,
                                  !question.isEmpty,
                                  let answer1 = data["answer1"] as? String,
                                  let answer2 = data["answer2"] as? String,
                                  let timestamp = data["timestamp"] as? Int64,
                                  timestamp > 0, timestamp <= Int64.max - 300_000 else {
                                return nil
                            }
                            return Caprice(
                                id: document.documentID, userID: authorID, type: type,
                                question: question, answer1: answer1, answer2: answer2,
                                price: data["price"] as? Double, timestamp: timestamp,
                                imageURL: data["imageUrl"] as? String ?? "",
                                visibleToUserIDs: data["visibleToUserIds"] as? [String] ?? [],
                                nearbyCell: data["nearbyCell"] as? String,
                                locationCell: data["locationCell"] as? String,
                                finalDecision: data["finalDecision"] as? Int,
                                finalDecisionAt: data["finalDecisionAt"] as? Int64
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
