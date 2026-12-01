import Foundation

@MainActor
final class OwnCapriceCommentNotificationsViewModel {
    private let observeComments: ObserveCapriceCommentsUseCase
    private let notifyComment: NotifyCapriceCommentUseCase
    private let currentUserIDProvider: @MainActor () -> String?

    private var observationVersion = 0
    private var notifiedCommentIDs: Set<String> = []

    init(
        observeComments: ObserveCapriceCommentsUseCase,
        notifyComment: NotifyCapriceCommentUseCase,
        currentUserIDProvider: @escaping @MainActor () -> String?
    ) {
        self.observeComments = observeComments
        self.notifyComment = notifyComment
        self.currentUserIDProvider = currentUserIDProvider
    }

    func observe(for userID: String) async {
        guard currentUserIDProvider() == userID else {
            reset()
            return
        }

        observationVersion += 1
        let version = observationVersion
        let startedAt = Date()

        do {
            let updates = observeComments.observeNewComments(for: userID, since: startedAt)
            for try await comments in updates {
                guard !Task.isCancelled,
                      observationVersion == version,
                      currentUserIDProvider() == userID else {
                    break
                }

                for comment in comments where comment.userID != userID {
                    guard notifiedCommentIDs.insert(comment.id).inserted else { continue }
                    do {
                        try await notifyComment.execute(comment, recipientUserID: userID)
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        notifiedCommentIDs.remove(comment.id)
                        let error = error as NSError
                        print("[CommentNotifications] \(error.domain) (\(error.code)): \(error.localizedDescription)")
                    }
                }
            }
        } catch is CancellationError {
        } catch {
            let error = error as NSError
            print("[CommentNotifications] \(error.domain) (\(error.code)): \(error.localizedDescription)")
        }
    }

    func reset() {
        observationVersion += 1
        notifiedCommentIDs.removeAll()
    }
}
