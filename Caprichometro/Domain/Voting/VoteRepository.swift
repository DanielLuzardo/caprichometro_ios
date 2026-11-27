enum CastVoteError: Int, Error {
    case missingUserID = 1
    case invalidCaprice
    case invalidOption
    case ownCaprice
    case pollClosed
    case notFriends
    case userBlocked
    case invalidVoteData
    case capriceNotVisible
    case voteNotFound
}

@MainActor
protocol VoteRepository: AnyObject {
    func castVote(_ vote: Vote) async throws -> Vote
    func updateVote(_ vote: Vote) async throws -> Vote
    func getUserVote(capriceID: String, voterID: String) async throws -> Vote?
    func getVotes(capriceID: String) async throws -> [Vote]
    func observeVotes(capriceID: String) -> AsyncThrowingStream<[Vote], Error>
}

@MainActor
protocol FinalDecisionRepository: AnyObject {
    func setFinalDecision(
        capriceID: String,
        authorID: String,
        option: Int,
        decidedAt: Int64
    ) async throws
}
