import Foundation

@MainActor
struct GetApproximatePlaceNameUseCase {
    private let repository: any ApproximatePlaceNameRepository

    init(repository: any ApproximatePlaceNameRepository) {
        self.repository = repository
    }

    func execute(cellID: String) async throws -> String? {
        guard let approximateLocation = NearbyCellGrid.centerLocation(for: cellID) else {
            return nil
        }
        return try await repository.placeName(for: approximateLocation)
    }
}
