@MainActor
protocol VoteRepository: AnyObject {
    func getVotes(capriceID: String) async throws -> [Vote]
}
