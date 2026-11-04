struct CapriceDetails {
    let caprice: Caprice
    let authorUsername: String?
}

enum CapriceDetailsError: Error {
    case notFound
    case invalidData
    case unavailable
}

@MainActor
protocol CapriceDetailsRepository: AnyObject {
    func getCaprice(id: String) async throws -> Caprice?
}
