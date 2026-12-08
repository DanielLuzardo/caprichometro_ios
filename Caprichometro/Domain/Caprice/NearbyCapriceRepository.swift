struct NearbyCapriceCandidate: Identifiable, Sendable {
    let caprice: Caprice
    let distanceMeters: Double

    var id: String { caprice.id }
}

struct NearbyCapricePageRequest: Sendable {
    let viewerUserID: String
    let location: ApproximateLocation
    let blockedUserIDs: Set<String>
    let repositoryToken: String
}

struct NearbyCapriceCandidatePage: Sendable {
    let candidates: [NearbyCapriceCandidate]
    let nextPageRequest: NearbyCapricePageRequest?

    var isComplete: Bool { nextPageRequest == nil }
}

struct NearbyCapriceBatch {
    let caprices: [Caprice]
    let isFromCache: Bool
    let isComplete: Bool
    let nextPageToken: String?

    init(
        caprices: [Caprice],
        isFromCache: Bool,
        isComplete: Bool,
        nextPageToken: String? = nil
    ) {
        self.caprices = caprices
        self.isFromCache = isFromCache
        self.isComplete = isComplete
        self.nextPageToken = nextPageToken
    }
}

typealias NearbyCapriceBatchHandler = @MainActor (NearbyCapriceBatch) async throws -> Void

@MainActor
protocol NearbyCapriceRepository: AnyObject {
    func getDiscoverableCaprices() async throws -> [Caprice]

    func streamDiscoverableCaprices(
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws

    func streamDiscoverableCaprices(
        around location: ApproximateLocation,
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws

    func streamFirstDiscoverableCapricePage(
        around location: ApproximateLocation,
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws

    func loadNextDiscoverableCapricePage(
        after pageToken: String,
        pageSize: Int
    ) async throws -> NearbyCapriceBatch
}

extension NearbyCapriceRepository {
    func streamFirstDiscoverableCapricePage(
        around location: ApproximateLocation,
        initialBatchSize: Int = 5,
        pageSize: Int = 20,
        includeCache: Bool = true,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        try await streamDiscoverableCaprices(
            around: location,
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
        NearbyCapriceBatch(caprices: [], isFromCache: false, isComplete: true)
    }

    func streamDiscoverableCaprices(
        around location: ApproximateLocation,
        initialBatchSize: Int = 5,
        pageSize: Int = 20,
        includeCache: Bool = true,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        try await streamDiscoverableCaprices(
            initialBatchSize: initialBatchSize,
            pageSize: pageSize,
            includeCache: includeCache,
            onBatch: onBatch
        )
    }

    func streamDiscoverableCaprices(
        initialBatchSize: Int = 5,
        pageSize: Int = 20,
        includeCache: Bool = true,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        let caprices = try await getDiscoverableCaprices()
        try await onBatch(
            NearbyCapriceBatch(caprices: caprices, isFromCache: false, isComplete: true)
        )
    }
}
