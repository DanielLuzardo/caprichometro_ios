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
        guard let data = document.data(),
              let caprice = FirestoreCapriceDecoder.decode(
                  id: document.documentID,
                  data: data,
                  requireValidTimestamp: true
              ) else {
            throw CapriceDetailsError.invalidData
        }
        return caprice
    }
}
