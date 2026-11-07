import FirebaseFirestore

@MainActor
final class FirestoreVoteRepository: VoteRepository {
    private lazy var database = Firestore.firestore()

    func getVotes(capriceID: String) async throws -> [Vote] {
        try Task.checkCancellation()
        let snapshot = try await database.collection("caprices").document(capriceID)
            .collection("votes").getDocuments(source: .server)
        try Task.checkCancellation()
        return snapshot.documents.compactMap { document in
            let data = document.data()
            guard let option = data["option"] as? Int, option == 1 || option == 2 else { return nil }
            return Vote(
                capriceID: capriceID,
                voterID: data["voterId"] as? String ?? document.documentID,
                option: option,
                timestamp: data["timestamp"] as? Int64 ?? 0
            )
        }
    }
}
