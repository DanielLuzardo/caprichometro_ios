struct NearbyCapriceCandidate: Identifiable, Sendable {
    let caprice: Caprice
    let distanceMeters: Double

    var id: String { caprice.id }
}

struct NearbyCapriceBatch {
    let caprices: [Caprice]
    let isFromCache: Bool
    let isComplete: Bool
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
}

extension NearbyCapriceRepository {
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
