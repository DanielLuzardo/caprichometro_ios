import Foundation

@MainActor
final class Base64ImageStorageRepository: ImageStorageRepository {
    func uploadCapriceImage(_ imageData: Data) async throws -> String {
        let imageURL = await Task.detached(priority: .userInitiated) {
            "data:image/webp;base64," + imageData.base64EncodedString()
        }.value

        try Task.checkCancellation()
        return imageURL
    }
}
