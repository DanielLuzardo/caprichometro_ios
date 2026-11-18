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
                                price: data["price"] as? Double,
                                timestamp: createdAt,
                                imageURL: data["imageUrl"] as? String ?? "",
                                visibleToUserIDs: visibleToUserIDs,
                                nearbyCell: data["nearbyCell"] as? String,
                                locationCell: data["locationCell"] as? String,
                                finalDecision: data["finalDecision"] as? Int,
                                finalDecisionAt: data["finalDecisionAt"] as? Int64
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

    func observeFinalDecisions(
        userID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[Caprice], Error> {
        let query = database.collection("caprices")
            .whereField("userId", isEqualTo: userID)

        return AsyncThrowingStream(bufferingPolicy: .bufferingNewest(10)) { continuation in
            let task = Task { @MainActor in
                do {
                    var isInitialSnapshot = true
                    for try await snapshot in query.snapshots {
                        try Task.checkCancellation()
                        if isInitialSnapshot {
                            isInitialSnapshot = false
                            continue
                        }

                        let caprices = snapshot.documentChanges.compactMap { change -> Caprice? in
                            guard change.type == .modified else { return nil }
                            let data = change.document.data()
                            guard
                                let finalDecision = data["finalDecision"] as? Int,
                                finalDecision == 1 || finalDecision == 2,
                                let finalDecisionAt = data["finalDecisionAt"] as? Int64,
                                finalDecisionAt > timestamp,
                                let authorID = data["userId"] as? String,
                                authorID == userID,
                                let type = data["type"] as? String,
                                let question = data["question"] as? String,
                                let answer1 = data["answer1"] as? String,
                                let answer2 = data["answer2"] as? String,
                                let createdAt = data["timestamp"] as? Int64,
                                createdAt > 0,
                                createdAt <= Int64.max - 300_000
                            else {
                                return nil
                            }

                            let rawVisibleToUserIDs = data["visibleToUserIds"]
                            let visibleToUserIDs = rawVisibleToUserIDs == nil
                                ? []
                                : (rawVisibleToUserIDs as? [String] ?? [authorID])

                            return Caprice(
                                id: change.document.documentID,
                                userID: authorID,
                                type: type,
                                question: question,
                                answer1: answer1,
                                answer2: answer2,
                                price: data["price"] as? Double,
                                timestamp: createdAt,
                                imageURL: data["imageUrl"] as? String ?? "",
                                visibleToUserIDs: visibleToUserIDs,
                                nearbyCell: data["nearbyCell"] as? String,
                                locationCell: data["locationCell"] as? String,
                                finalDecision: finalDecision,
                                finalDecisionAt: finalDecisionAt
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
