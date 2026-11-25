import Foundation

@MainActor
struct GetCapriceMediaUseCase {
    private let repository: any CapriceMediaRepository

    init(repository: any CapriceMediaRepository) {
        self.repository = repository
    }

    func execute(capriceID: String) async throws -> String? {
        let trimmedID = capriceID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else { return nil }
        try Task.checkCancellation()
        return try await repository.getCapriceImageURL(capriceID: trimmedID)
    }

    func clearCache() {
        repository.clearCache()
    }
}
