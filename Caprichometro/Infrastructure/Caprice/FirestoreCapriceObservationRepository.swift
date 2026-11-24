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
                            guard let caprice = FirestoreCapriceDecoder.decode(
                                id: document.documentID,
                                data: document.data(),
                                requireValidTimestamp: true,
                                expectedUserID: userID
                            ), caprice.timestamp > timestamp else {
                                return nil
                            }
                            return caprice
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
                                finalDecisionAt > timestamp
                            else {
                                return nil
                            }

                            return FirestoreCapriceDecoder.decode(
                                id: change.document.documentID,
                                data: data,
                                requireValidTimestamp: true,
                                expectedUserID: userID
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
