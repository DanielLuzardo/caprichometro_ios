import Foundation
import Observation

@MainActor
@Observable
final class CapriceCommentsViewModel {
    private(set) var comments: [CapriceComment] = []
    private(set) var isSending = false
    private(set) var deletingCommentIDs = Set<String>()
    private(set) var deleteErrorMessage: String?
    private(set) var loadErrorMessage: String?
    private(set) var sendErrorMessage: String?

    private let capriceID: String
    private let observeComments: ObserveCapriceCommentsUseCase
    private let postComment: PostCapriceCommentUseCase
    private let deleteComment: DeleteCapriceCommentUseCase
    private let currentUserID: @MainActor () -> String?
    private let isPreview: Bool

    init(
        capriceID: String,
        observeComments: ObserveCapriceCommentsUseCase,
        postComment: PostCapriceCommentUseCase,
        deleteComment: DeleteCapriceCommentUseCase,
        currentUserID: @escaping @MainActor () -> String?,
        isPreview: Bool = false
    ) {
        self.capriceID = capriceID
        self.observeComments = observeComments
        self.postComment = postComment
        self.deleteComment = deleteComment
        self.currentUserID = currentUserID
        self.isPreview = isPreview
    }

    func observe(limit: Int?) async {
        guard !isPreview, let userID = currentUserID() else { return }
        do {
            for try await updated in observeComments.execute(capriceID: capriceID, limit: limit) {
                guard !Task.isCancelled, currentUserID() == userID else { break }
                comments = updated
                loadErrorMessage = nil
            }
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled, currentUserID() == userID else { return }
            loadErrorMessage = "No se pudieron cargar los comentarios."
        }
    }

    func canDelete(_ comment: CapriceComment) -> Bool {
        !isPreview && currentUserID() == comment.userID
    }

    func delete(_ comment: CapriceComment) async {
        guard canDelete(comment), !deletingCommentIDs.contains(comment.id),
              let userID = currentUserID() else { return }
        deletingCommentIDs.insert(comment.id)
        defer { deletingCommentIDs.remove(comment.id) }
        do {
            try await deleteComment.execute(comment, userID: userID)
            guard currentUserID() == userID else { return }
            deleteErrorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            guard currentUserID() == userID else { return }
            deleteErrorMessage = "No se pudo eliminar el comentario. Inténtalo otra vez."
        }
    }

    func send(_ text: String) async -> Bool {
        guard !isSending else { return false }
        guard let userID = currentUserID() else {
            sendErrorMessage = "Inicia sesión para comentar."
            return false
        }
        isSending = true
        defer { isSending = false }
        do {
            try await postComment.execute(capriceID: capriceID, userID: userID, text: text)
            guard currentUserID() == userID else { return false }
            sendErrorMessage = nil
            return true
        } catch let error as PostCapriceCommentError {
            switch error {
            case .missingUser: sendErrorMessage = "Inicia sesión para comentar."
            case .emptyText: sendErrorMessage = "Escribe un comentario."
            case .textTooLong: sendErrorMessage = "Máximo 200 caracteres."
            }
        } catch {
            sendErrorMessage = "No se pudo enviar el comentario. Inténtalo otra vez."
        }
        return false
    }
}
