import Foundation
import Observation

@MainActor
@Observable
final class CapriceMediaStore {
    private let getMediaUseCase: GetCapriceMediaUseCase?

    init(getMediaUseCase: GetCapriceMediaUseCase? = nil) {
        self.getMediaUseCase = getMediaUseCase
    }

    func imageURL(for capriceID: String) async throws -> String? {
        guard let getMediaUseCase else { return nil }
        return try await getMediaUseCase.execute(capriceID: capriceID)
    }

    func clearCache() {
        getMediaUseCase?.clearCache()
    }
}
