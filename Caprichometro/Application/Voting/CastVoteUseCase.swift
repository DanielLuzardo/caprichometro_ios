import Foundation

@MainActor
struct CastVoteUseCase {
    private let repository: any VoteRepository
    private let currentTimestamp: @MainActor () -> Int64

    init(
        repository: any VoteRepository,
        currentTimestamp: @escaping @MainActor () -> Int64 = {
            Int64(Date().timeIntervalSince1970 * 1_000)
        }
    ) {
        self.repository = repository
        self.currentTimestamp = currentTimestamp
    }

    func execute(caprice: Caprice, voterID: String, option: Int, allowChange: Bool = false) async throws -> Vote {
        guard !voterID.isEmpty else { throw CastVoteError.missingUserID }
        guard !caprice.id.isEmpty, !caprice.userID.isEmpty else { throw CastVoteError.invalidCaprice }
        guard voterID != caprice.userID else { throw CastVoteError.ownCaprice }
        guard caprice.isVisible(to: voterID) else { throw CastVoteError.capriceNotVisible }
        guard option == 1 || option == 2 else { throw CastVoteError.invalidOption }
        let now = currentTimestamp()
        guard now < caprice.expirationTimestamp else { throw CastVoteError.pollClosed }
        try Task.checkCancellation()
        let vote = Vote(
            capriceID: caprice.id,
            voterID: voterID,
            option: option,
            timestamp: now
        )
        if allowChange {
            return try await repository.updateVote(vote)
        }
        return try await repository.castVote(vote)
    }
}
