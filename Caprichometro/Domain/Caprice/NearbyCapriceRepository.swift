@MainActor
protocol NearbyCapriceRepository: AnyObject {
    func getDiscoverableCaprices() async throws -> [Caprice]
}
