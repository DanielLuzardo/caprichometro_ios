@MainActor
protocol CapriceMediaRepository: AnyObject {
    func getCapriceImageURL(capriceID: String) async throws -> String?
    func clearCache()
}

extension CapriceMediaRepository {
    func clearCache() {}
}
