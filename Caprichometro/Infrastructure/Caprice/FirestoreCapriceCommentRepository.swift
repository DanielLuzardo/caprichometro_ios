import FirebaseAuth
import FirebaseFirestore

enum CapriceCommentRepositoryError: Error {
    case invalidCaprice
    case invalidAuthor
    case invalidSession
}

@MainActor
final class FirestoreCapriceCommentRepository: CapriceCommentRepository {
    private lazy var database = Firestore.firestore()

    func observe(capriceID: String, limit: Int?) -> AsyncThrowingStream<[CapriceComment], Error> {
        guard !capriceID.isEmpty, limit.map({ $0 > 0 }) ?? true else {
            return AsyncThrowingStream { $0.finish(throwing: CapriceCommentRepositoryError.invalidCaprice) }
        }

        let orderedQuery = database.collection("caprices").document(capriceID)
            .collection("comments")
            .order(by: "createdAt", descending: true)
        let query = limit.map { orderedQuery.limit(to: $0) } ?? orderedQuery

        return AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let observation = Task { @MainActor in
                do {
                    for try await snapshot in query.snapshots(includeMetadataChanges: true) {
                        try Task.checkCancellation()
                        let comments = snapshot.documents.compactMap { document in
                            Self.decodeComment(document, capriceID: capriceID)
                        }
                        continuation.yield(comments)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in observation.cancel() }
        }
    }

    func observeNewComments(
        for capriceOwnerUserID: String,
        since date: Date
    ) -> AsyncThrowingStream<[CapriceComment], Error> {
        guard !capriceOwnerUserID.isEmpty else {
            return AsyncThrowingStream {
                $0.finish(throwing: CapriceCommentRepositoryError.invalidAuthor)
            }
        }

        let query = database.collectionGroup("comments")
            .whereField("capriceOwnerUserId", isEqualTo: capriceOwnerUserID)
            .whereField("createdAt", isGreaterThan: Timestamp(date: date))
            .order(by: "createdAt", descending: true)
            .limit(to: 50)

        return AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let observation = Task { @MainActor in
                do {
                    for try await snapshot in query.snapshots(includeMetadataChanges: false) {
                        try Task.checkCancellation()
                        let comments = snapshot.documentChanges.compactMap { change -> CapriceComment? in
                            guard change.type == .added,
                                  let capriceID = change.document.reference.parent.parent?.documentID else {
                                return nil
                            }
                            return Self.decodeComment(change.document, capriceID: capriceID)
                        }
                        if !comments.isEmpty {
                            continuation.yield(comments)
                        }
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in observation.cancel() }
        }
    }

    func add(capriceID: String, userID: String, username: String, text: String) async throws {
        guard Auth.auth().currentUser?.uid == userID else {
            throw CapriceCommentRepositoryError.invalidSession
        }
        let caprice = database.collection("caprices").document(capriceID)
        let capriceSnapshot = try await caprice.getDocument(source: .server)
        guard capriceSnapshot.exists,
              let capriceOwnerUserID = capriceSnapshot.data()?["userId"] as? String,
              !capriceOwnerUserID.isEmpty else {
            throw CapriceCommentRepositoryError.invalidCaprice
        }
        try Task.checkCancellation()
        guard Auth.auth().currentUser?.uid == userID else {
            throw CapriceCommentRepositoryError.invalidSession
        }
        try await caprice.collection("comments").addDocument(data: [
            "userId": userID,
            "username": username,
            "text": text,
            "createdAt": FieldValue.serverTimestamp(),
            "capriceOwnerUserId": capriceOwnerUserID
        ])
    }

    func delete(capriceID: String, commentID: String, userID: String) async throws {
        guard !capriceID.isEmpty, !commentID.isEmpty else {
            throw CapriceCommentRepositoryError.invalidCaprice
        }
        guard Auth.auth().currentUser?.uid == userID else {
            throw CapriceCommentRepositoryError.invalidSession
        }
        try Task.checkCancellation()
        try await database.collection("caprices").document(capriceID)
            .collection("comments").document(commentID).delete()
    }

    private static func decodeComment(
        _ document: QueryDocumentSnapshot,
        capriceID: String
    ) -> CapriceComment? {
        let data = document.data()
        guard let userID = data["userId"] as? String, !userID.isEmpty,
              let username = data["username"] as? String, !username.isEmpty,
              let text = data["text"] as? String, !text.isEmpty,
              let createdAt = data["createdAt"] as? Timestamp else { return nil }
        return CapriceComment(
            id: document.documentID,
            capriceID: capriceID,
            userID: userID,
            username: username,
            text: text,
            createdAt: createdAt.dateValue()
        )
    }
}
