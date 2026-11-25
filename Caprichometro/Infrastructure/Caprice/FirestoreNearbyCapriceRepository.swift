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
        try await streamDiscoverableCaprices(
            nearbyCellIDs: [],
            initialBatchSize: initialBatchSize,
            pageSize: pageSize,
            includeCache: includeCache,
            onBatch: onBatch
        )
    }

    func streamDiscoverableCaprices(
        around location: ApproximateLocation,
        initialBatchSize: Int = 5,
        pageSize: Int = 20,
        includeCache: Bool = true,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        try await streamDiscoverableCaprices(
            nearbyCellIDs: NearbyCellGrid.nearbyCellIDs(around: location),
            initialBatchSize: initialBatchSize,
            pageSize: pageSize,
            includeCache: includeCache,
            onBatch: onBatch
        )
    }

    private func streamDiscoverableCaprices(
        nearbyCellIDs: [String],
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        let caprices = database.collection("caprices")
        let baseQuery = caprices
            .whereField("nearbyCell", isNotEqualTo: "")
            .order(by: "nearbyCell")
        let nearbyQuery: Query? = nearbyCellIDs.isEmpty ? nil : caprices
            .whereField("nearbyCell", in: nearbyCellIDs)
            .order(by: "timestamp", descending: true)

        var cachedCaprices: [Caprice] = []
        if includeCache {
            do {
                let cachedQuery = nearbyQuery ?? baseQuery
                let cachedSnapshot = try await cachedQuery
                    .limit(to: max(1, initialBatchSize))
                    .getDocuments(source: .cache)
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

        if let nearbyQuery {
            let nearbyDocuments: [QueryDocumentSnapshot]
            do {
                try Task.checkCancellation()
                let nearbySnapshot = try await nearbyQuery
                    .limit(to: max(1, initialBatchSize))
                    .getDocuments(source: .server)
                nearbyDocuments = nearbySnapshot.documents
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // If the local-cell composite index is unavailable, the global query still works.
                nearbyDocuments = []
            }

            for document in nearbyDocuments {
                guard let caprice = Self.decodeCaprice(document),
                      collectedIDs.insert(caprice.id).inserted else {
                    continue
                }
                collected.append(caprice)
            }

            if !collected.isEmpty {
                let nearbyCaprices = collected + cachedCaprices.filter {
                    !collectedIDs.contains($0.id)
                }
                try Task.checkCancellation()
                try await onBatch(
                    NearbyCapriceBatch(
                        caprices: nearbyCaprices,
                        isFromCache: false,
                        isComplete: false
                    )
                )
            }
        }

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
        FirestoreCapriceDecoder.decode(
            id: document.documentID,
            data: document.data(),
            requireValidTimestamp: true,
            requireNonEmptyNearbyCell: true
        )
    }
}
