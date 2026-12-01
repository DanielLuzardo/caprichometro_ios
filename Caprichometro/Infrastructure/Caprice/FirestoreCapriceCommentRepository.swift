import FirebaseAuth
import FirebaseFirestore

enum CapriceCommentRepositoryError: Error {
    case invalidCaprice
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
                        let comments = snapshot.documents.compactMap { document -> CapriceComment? in
                            let data = document.data()
                            guard let userID = data["userId"] as? String, !userID.isEmpty,
                                  let username = data["username"] as? String, !username.isEmpty,
                                  let text = data["text"] as? String, !text.isEmpty,
                                  let createdAt = data["createdAt"] as? Timestamp else { return nil }
                            return CapriceComment(
                                id: document.documentID,
                                userID: userID,
                                username: username,
                                text: text,
                                createdAt: createdAt.dateValue()
                            )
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

    func add(capriceID: String, userID: String, username: String, text: String) async throws {
        guard Auth.auth().currentUser?.uid == userID else {
            throw CapriceCommentRepositoryError.invalidSession
        }
        let caprice = database.collection("caprices").document(capriceID)
        guard try await caprice.getDocument(source: .server).exists else {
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
            "createdAt": FieldValue.serverTimestamp()
        ])
    }
}
