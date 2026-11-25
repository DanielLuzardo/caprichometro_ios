import FirebaseFirestore

@MainActor
final class FirestoreNearbyCapriceRepository: NearbyCapriceRepository {
    private struct PageState {
        let lastDocument: QueryDocumentSnapshot
        let seenDocumentIDs: Set<String>
    }

    private let database: Firestore
    private let localCacheLimit = 50
    private var pageStates: [String: PageState] = [:]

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
        try await streamAllPages(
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
        try await streamAllPages(
            nearbyCellIDs: NearbyCellGrid.nearbyCellIDs(around: location),
            initialBatchSize: initialBatchSize,
            pageSize: pageSize,
            includeCache: includeCache,
            onBatch: onBatch
        )
    }

    func streamFirstDiscoverableCapricePage(
        around location: ApproximateLocation,
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        try await streamFirstPage(
            nearbyCellIDs: NearbyCellGrid.nearbyCellIDs(around: location),
            initialBatchSize: initialBatchSize,
            pageSize: pageSize,
            includeCache: includeCache,
            onBatch: onBatch
        )
    }

    func loadNextDiscoverableCapricePage(
        after pageToken: String,
        pageSize: Int
    ) async throws -> NearbyCapriceBatch {
        guard let initialState = pageStates[pageToken] else {
            return NearbyCapriceBatch(caprices: [], isFromCache: false, isComplete: true)
        }

        let baseQuery = database.collection("caprices")
            .whereField("nearbyCell", isNotEqualTo: "")
            .order(by: "nearbyCell")
        var currentState = initialState
        let limit = max(1, pageSize)

        while true {
            try Task.checkCancellation()
            let snapshot = try await baseQuery
                .start(afterDocument: currentState.lastDocument)
                .limit(to: limit)
                .getDocuments(source: .server)

            var seenDocumentIDs = currentState.seenDocumentIDs
            let caprices = snapshot.documents.compactMap { document -> Caprice? in
                guard seenDocumentIDs.insert(document.documentID).inserted else { return nil }
                return Self.decodeCaprice(document)
            }
            let hasMorePages = snapshot.documents.count >= limit
                && snapshot.documents.last != nil

            if !caprices.isEmpty || !hasMorePages {
                let nextPageToken: String?
                if hasMorePages, let lastDocument = snapshot.documents.last {
                    let token = UUID().uuidString
                    pageStates[token] = PageState(
                        lastDocument: lastDocument,
                        seenDocumentIDs: seenDocumentIDs
                    )
                    nextPageToken = token
                } else {
                    nextPageToken = nil
                }
                pageStates[pageToken] = nil

                return NearbyCapriceBatch(
                    caprices: caprices,
                    isFromCache: false,
                    isComplete: nextPageToken == nil,
                    nextPageToken: nextPageToken
                )
            }

            guard let lastDocument = snapshot.documents.last else {
                return NearbyCapriceBatch(caprices: [], isFromCache: false, isComplete: true)
            }
            currentState = PageState(
                lastDocument: lastDocument,
                seenDocumentIDs: seenDocumentIDs
            )
        }
    }

    private func streamAllPages(
        nearbyCellIDs: [String],
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        var nextPageToken: String?
        try await streamFirstPage(
            nearbyCellIDs: nearbyCellIDs,
            initialBatchSize: initialBatchSize,
            pageSize: pageSize,
            includeCache: includeCache
        ) { batch in
            if !batch.isFromCache {
                nextPageToken = batch.nextPageToken
            }
            try await onBatch(batch)
        }

        while let pageToken = nextPageToken {
            try Task.checkCancellation()
            let batch = try await loadNextDiscoverableCapricePage(
                after: pageToken,
                pageSize: pageSize
            )
            nextPageToken = batch.nextPageToken
            try await onBatch(batch)
        }
    }

    private func streamFirstPage(
        nearbyCellIDs: [String],
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        pageStates.removeAll()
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
                    .limit(to: localCacheLimit)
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

        }

        try Task.checkCancellation()
        let firstPageLimit = max(1, min(initialBatchSize, pageSize))
        let snapshot = try await baseQuery
            .limit(to: firstPageLimit)
            .getDocuments(source: .server)
        for document in snapshot.documents {
            guard let caprice = Self.decodeCaprice(document),
                  collectedIDs.insert(caprice.id).inserted else {
                continue
            }
            collected.append(caprice)
        }

        let hasMorePages = snapshot.documents.count >= firstPageLimit
            && snapshot.documents.last != nil
        let nextPageToken: String?
        if hasMorePages, let lastDocument = snapshot.documents.last {
            let token = UUID().uuidString
            pageStates[token] = PageState(
                lastDocument: lastDocument,
                seenDocumentIDs: collectedIDs.union(cachedCaprices.map(\.id))
            )
            nextPageToken = token
        } else {
            nextPageToken = nil
        }

        let pageCaprices = collected + cachedCaprices.filter {
            !collectedIDs.contains($0.id)
        }
        try Task.checkCancellation()
        try await onBatch(
            NearbyCapriceBatch(
                caprices: pageCaprices,
                isFromCache: false,
                isComplete: nextPageToken == nil,
                nextPageToken: nextPageToken
            )
        )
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
