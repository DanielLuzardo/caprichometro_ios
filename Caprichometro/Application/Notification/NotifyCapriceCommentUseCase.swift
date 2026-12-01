import Foundation

@MainActor
struct NotifyCapriceCommentUseCase {
    private let repository: any CapriceNotificationRepository

    init(repository: any CapriceNotificationRepository) {
        self.repository = repository
    }

    func execute(_ comment: CapriceComment, recipientUserID: String) async throws {
        guard comment.userID != recipientUserID else { return }
        guard try await repository.requestAuthorization() else { return }
        try Task.checkCancellation()
        try await repository.showComment(comment, recipientUserID: recipientUserID)
    }
}
