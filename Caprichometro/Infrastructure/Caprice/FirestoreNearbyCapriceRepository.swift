import FirebaseFirestore

@MainActor
final class FirestoreNearbyCapriceRepository: NearbyCapriceRepository {
    private let database: Firestore

    init(database: Firestore) {
        self.database = database
    }

    func getDiscoverableCaprices() async throws -> [Caprice] {
        let pageSize = 20
        var snapshots: [QueryDocumentSnapshot] = []
        var lastDocument: QueryDocumentSnapshot?

        while true {
            try Task.checkCancellation()
            var query: Query = database.collection("caprices")
                .whereField("nearbyCell", isNotEqualTo: "")
                .order(by: "nearbyCell")
                .limit(to: pageSize)

            if let lastDocument {
                query = query.start(afterDocument: lastDocument)
            }

            let snapshot = try await query
                .getDocuments(source: .server)
            snapshots.append(contentsOf: snapshot.documents)
            guard snapshot.documents.count == pageSize,
                  let nextLastDocument = snapshot.documents.last else { break }
            lastDocument = nextLastDocument
        }

        try Task.checkCancellation()
        return snapshots.compactMap(Self.decodeCaprice)
    }

    func streamDiscoverableCaprices(
        initialBatchSize: Int = 5,
        pageSize: Int = 20,
        includeCache: Bool = true,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        let baseQuery = database.collection("caprices")
            .whereField("nearbyCell", isNotEqualTo: "")
            .order(by: "nearbyCell")

        var cachedCaprices: [Caprice] = []
        if includeCache {
            do {
                let cachedSnapshot = try await baseQuery.getDocuments(source: .cache)
                cachedCaprices = cachedSnapshot.documents.compactMap(Self.decodeCaprice)
                if !cachedCaprices.isEmpty {
                    try Task.checkCancellation()
                    try await onBatch(
                        NearbyCapriceBatch(
                            caprices: cachedCaprices,
                            isFromCache: true,
                            isComplete: false
                        )
                    )
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // An empty or unavailable local cache does not prevent a server request.
            }
        }

        var collected: [Caprice] = []
        var collectedIDs = Set<String>()
        var lastDocument: QueryDocumentSnapshot?
        var isFirstPage = true

        while true {
            try Task.checkCancellation()
            let currentLimit = max(1, isFirstPage ? initialBatchSize : pageSize)
            var query = baseQuery.limit(to: currentLimit)
            if let lastDocument {
                query = query.start(afterDocument: lastDocument)
            }

            let snapshot = try await query.getDocuments(source: .server)
            for document in snapshot.documents {
                guard let caprice = Self.decodeCaprice(document),
                      collectedIDs.insert(caprice.id).inserted else {
                    continue
                }
                collected.append(caprice)
            }

            let hasMorePages = snapshot.documents.count >= currentLimit
                && snapshot.documents.last != nil
            let pageCaprices: [Caprice]
            if hasMorePages && !cachedCaprices.isEmpty {
                pageCaprices = collected + cachedCaprices.filter { !collectedIDs.contains($0.id) }
            } else {
                pageCaprices = collected
            }

            try Task.checkCancellation()
            try await onBatch(
                NearbyCapriceBatch(
                    caprices: pageCaprices,
                    isFromCache: false,
                    isComplete: !hasMorePages
                )
            )

            guard hasMorePages, let nextLastDocument = snapshot.documents.last else { break }
            lastDocument = nextLastDocument
            isFirstPage = false
        }
    }

    private static func decodeCaprice(_ document: QueryDocumentSnapshot) -> Caprice? {
        let data = document.data()
        guard let userID = data["userId"] as? String, !userID.isEmpty,
              let nearbyCell = data["nearbyCell"] as? String, !nearbyCell.isEmpty,
              let type = data["type"] as? String,
              let question = data["question"] as? String,
              let answer1 = data["answer1"] as? String,
              let answer2 = data["answer2"] as? String,
              let timestamp = data["timestamp"] as? Int64,
              timestamp > 0,
              timestamp <= Int64.max - 300_000 else {
            return nil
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
            nearbyCell: nearbyCell,
            locationCell: data["locationCell"] as? String,
            finalDecision: data["finalDecision"] as? Int,
            finalDecisionAt: data["finalDecisionAt"] as? Int64
        )
    }
}
