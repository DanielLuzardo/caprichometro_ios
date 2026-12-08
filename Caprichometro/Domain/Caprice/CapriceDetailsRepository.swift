struct CapriceDetails {
    let caprice: Caprice
    let authorUsername: String?
    let authorPhotoURL: String?

    init(caprice: Caprice, authorUsername: String?, authorPhotoURL: String? = nil) {
        self.caprice = caprice
        self.authorUsername = authorUsername
        self.authorPhotoURL = authorPhotoURL
    }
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
