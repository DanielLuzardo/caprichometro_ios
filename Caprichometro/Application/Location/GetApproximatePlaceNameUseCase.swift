import Foundation

@MainActor
struct GetApproximatePlaceNameUseCase {
    private let repository: any ApproximatePlaceNameRepository

    init(repository: any ApproximatePlaceNameRepository) {
        self.repository = repository
    }

    func execute(nearbyCell: String) async throws -> String? {
        guard let approximateLocation = NearbyCellGrid.centerLocation(for: nearbyCell) else {
            return nil
        }
        return try await repository.placeName(for: approximateLocation)
    }
}
