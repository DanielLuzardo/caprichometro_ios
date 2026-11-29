import FirebaseFirestore

@MainActor
final class FirestoreCapriceObservationRepository: CapriceObservationRepository {
    private let database: Firestore

    init(database: Firestore) {
        self.database = database
    }

    func observeFriendUpdates(
        userID: String,
        since timestamp: Int64
    ) -> AsyncThrowingStream<[FriendCapriceUpdate], Error> {
        let query = database
            .collection("caprices")
            .whereField("userId", isEqualTo: userID)
            .order(by: "timestamp", descending: true)
            .limit(to: 10)

        return AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    for try await snapshot in query.snapshots {
                        try Task.checkCancellation()
                        var updates: [FriendCapriceUpdate] = []
                        for change in snapshot.documentChanges {
                            let data = change.document.data()
                            guard let caprice = FirestoreCapriceDecoder.decode(
                                id: change.document.documentID,
                                data: data,
                                requireValidTimestamp: true,
                                expectedUserID: userID
                            ) else {
                                continue
                            }

                            switch change.type {
                            case .added:
                                if caprice.timestamp > timestamp {
                                    updates.append(.newCaprice(caprice))
                                }
                                if Self.hasNewFinalDecision(in: data, since: timestamp) {
                                    updates.append(.finalDecision(caprice))
                                }

                            case .modified:
                                if Self.hasNewFinalDecision(in: data, since: timestamp) {
                                    updates.append(.finalDecision(caprice))
                                }

                            case .removed:
                                continue
                            }
                        }

                        if !updates.isEmpty {
                            continuation.yield(updates)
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

    private static func hasNewFinalDecision(in data: [String: Any], since timestamp: Int64) -> Bool {
        guard
            let decision = data["finalDecision"] as? Int,
            decision == 1 || decision == 2,
            let decidedAt = data["finalDecisionAt"] as? Int64
        else {
            return false
        }
        return decidedAt > timestamp
    }
}
