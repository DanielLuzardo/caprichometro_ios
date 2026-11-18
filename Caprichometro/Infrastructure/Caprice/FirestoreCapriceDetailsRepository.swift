import FirebaseFirestore

@MainActor
final class FirestoreCapriceDetailsRepository: CapriceDetailsRepository {
    private let database: Firestore

    init(database: Firestore) {
        self.database = database
    }

    func getCaprice(id: String) async throws -> Caprice? {
        let document = try await database.collection("caprices")
            .document(id)
            .getDocument(source: .server)

        guard document.exists else { return nil }
        guard
            let data = document.data(),
            let userID = data["userId"] as? String,
            !userID.isEmpty,
            let type = data["type"] as? String,
            let question = data["question"] as? String,
            let answer1 = data["answer1"] as? String,
            let answer2 = data["answer2"] as? String,
            let timestamp = data["timestamp"] as? Int64,
            timestamp > 0,
            timestamp <= Int64.max - 300_000
        else {
            throw CapriceDetailsError.invalidData
        }
        let rawVisibleToUserIDs = data["visibleToUserIds"]
        let visibleToUserIDs = rawVisibleToUserIDs == nil
            ? []
            : (rawVisibleToUserIDs as? [String] ?? [userID])

        return Caprice(
            id: document.documentID,
            userID: userID,
            type: type,
            question: question,
            answer1: answer1,
            answer2: answer2,
            price: data["price"] as? Double,
            timestamp: timestamp,
            imageURL: data["imageUrl"] as? String ?? "",
            visibleToUserIDs: visibleToUserIDs,
            nearbyCell: data["nearbyCell"] as? String,
            locationCell: data["locationCell"] as? String,
            finalDecision: data["finalDecision"] as? Int,
            finalDecisionAt: data["finalDecisionAt"] as? Int64
        )
    }
}
