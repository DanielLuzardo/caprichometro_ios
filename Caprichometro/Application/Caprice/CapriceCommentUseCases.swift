import Foundation

enum PostCapriceCommentError: Error {
    case missingUser
    case emptyText
    case textTooLong
}

enum DeleteCapriceCommentError: Error {
    case notAuthor
    case invalidComment
}

@MainActor
struct DeleteCapriceCommentUseCase {
    private let repository: any CapriceCommentRepository

    init(repository: any CapriceCommentRepository) {
        self.repository = repository
    }

    func execute(_ comment: CapriceComment, userID: String) async throws {
        guard !comment.id.isEmpty, !comment.capriceID.isEmpty else {
            throw DeleteCapriceCommentError.invalidComment
        }
        guard !userID.isEmpty, comment.userID == userID else {
            throw DeleteCapriceCommentError.notAuthor
        }
        try Task.checkCancellation()
        try await repository.delete(
            capriceID: comment.capriceID,
            commentID: comment.id,
            userID: userID
        )
    }
}

@MainActor
struct ObserveCapriceCommentsUseCase {
    private let repository: any CapriceCommentRepository

    init(repository: any CapriceCommentRepository) {
        self.repository = repository
    }

    func execute(capriceID: String, limit: Int?) -> AsyncThrowingStream<[CapriceComment], Error> {
        repository.observe(capriceID: capriceID, limit: limit)
    }

    func observeNewComments(
        for capriceOwnerUserID: String,
        since date: Date
    ) -> AsyncThrowingStream<[CapriceComment], Error> {
        repository.observeNewComments(for: capriceOwnerUserID, since: date)
    }
}

@MainActor
struct PostCapriceCommentUseCase {
    static let maximumLength = 200

    private let repository: any CapriceCommentRepository
    private let getProfile: GetUserProfileUseCase

    init(repository: any CapriceCommentRepository, getProfile: GetUserProfileUseCase) {
        self.repository = repository
        self.getProfile = getProfile
    }

    func execute(capriceID: String, userID: String, text: String) async throws {
        guard !userID.isEmpty else { throw PostCapriceCommentError.missingUser }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PostCapriceCommentError.emptyText }
        guard trimmed.count <= Self.maximumLength else { throw PostCapriceCommentError.textTooLong }

        let profile = try await getProfile.execute(userID: userID)
        try Task.checkCancellation()
        try await repository.add(
            capriceID: capriceID,
            userID: userID,
            username: profile.username,
            text: trimmed
        )
    }
}
