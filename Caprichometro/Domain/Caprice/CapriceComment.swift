import Foundation

struct CapriceComment: Identifiable, Sendable {
    let id: String
    let userID: String
    let username: String
    let text: String
    let createdAt: Date
}

@MainActor
protocol CapriceCommentRepository: AnyObject {
    func observe(capriceID: String, limit: Int?) -> AsyncThrowingStream<[CapriceComment], Error>
    func add(capriceID: String, userID: String, username: String, text: String) async throws
}
