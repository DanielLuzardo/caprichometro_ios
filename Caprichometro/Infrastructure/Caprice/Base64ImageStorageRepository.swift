import Foundation

@MainActor
final class Base64ImageStorageRepository: ImageStorageRepository {
    private let maximumDataURICharacters = 900_000

    func uploadCapriceImage(_ imageData: Data) async throws -> String {
        let imageURL = await Task.detached(priority: .userInitiated) {
            "data:image/webp;base64," + imageData.base64EncodedString()
        }.value

        try Task.checkCancellation()
        guard imageURL.utf8.count <= maximumDataURICharacters else {
            throw CapriceImageError.imageTooLarge
        }
        return imageURL
    }
}
