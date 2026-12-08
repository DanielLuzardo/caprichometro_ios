import Foundation

@MainActor
struct UpdateUserPhotoUseCase {
    private let repository: any UserProfileRepository

    init(repository: any UserProfileRepository) {
        self.repository = repository
    }

    func execute(userID: String, imageData: Data?) async throws -> String {
        let photoURL = imageData.map {
            "data:image/webp;base64,\($0.base64EncodedString())"
        } ?? ""

        try await repository.updatePhotoURL(photoURL, for: userID)
        return photoURL
    }
}
