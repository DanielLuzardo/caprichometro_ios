import Foundation

@MainActor
protocol ImageStorageRepository: AnyObject {
    func uploadCapriceImage(_ imageData: Data) async throws -> String
}
