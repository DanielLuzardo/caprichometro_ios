@MainActor
struct GetCapriceDetailsUseCase {
    private let repository: any CapriceDetailsRepository

    init(repository: any CapriceDetailsRepository) {
        self.repository = repository
    }

    func execute(capriceID: String) async throws -> Caprice? {
        guard !capriceID.isEmpty, !capriceID.contains("/") else {
            throw CapriceDetailsError.unavailable
        }

        return try await repository.getCaprice(id: capriceID)
    }
}
