import Foundation
import Observation

@MainActor
@Observable
final class FeedPollResultViewModel {
    private(set) var results: [String: FeedPollResult] = [:]
    private(set) var loadingCapriceIDs: Set<String> = []
    private(set) var errorMessages: [String: String] = [:]

    private let getFeedPollResultUseCase: GetFeedPollResultUseCase

    init(getFeedPollResultUseCase: GetFeedPollResultUseCase) {
        self.getFeedPollResultUseCase = getFeedPollResultUseCase
    }

    func loadIfNeeded(for caprice: Caprice, at date: Date) async {
        guard Int64(date.timeIntervalSince1970 * 1_000) >= caprice.expirationTimestamp,
              results[caprice.id] == nil,
              !loadingCapriceIDs.contains(caprice.id) else {
            return
        }

        await load(for: caprice)
    }

    func retry(for caprice: Caprice) async {
        errorMessages[caprice.id] = nil
        await load(for: caprice)
    }

    private func load(for caprice: Caprice) async {
        guard !loadingCapriceIDs.contains(caprice.id) else { return }
        loadingCapriceIDs.insert(caprice.id)
        errorMessages[caprice.id] = nil
        defer { loadingCapriceIDs.remove(caprice.id) }

        do {
            let result = try await getFeedPollResultUseCase.execute(for: caprice)
            try Task.checkCancellation()
            results[caprice.id] = result
        } catch is CancellationError {
            // A card leaving the feed cancels its read without showing an error.
        } catch {
            guard !Task.isCancelled else { return }
            errorMessages[caprice.id] = "No se pudo cargar el resultado."
        }
    }
}
