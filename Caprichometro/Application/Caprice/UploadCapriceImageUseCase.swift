import Foundation

@MainActor
struct UploadCapriceImageUseCase {
    private let repository: any ImageStorageRepository

    init(repository: any ImageStorageRepository) {
        self.repository = repository
    }

    func execute(_ imageData: Data) async throws -> String {
        try await repository.uploadCapriceImage(imageData)
    }
}
