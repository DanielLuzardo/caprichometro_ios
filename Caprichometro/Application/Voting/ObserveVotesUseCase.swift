@MainActor
struct ObserveVotesUseCase {
    private let repository: any VoteRepository

    init(repository: any VoteRepository) {
        self.repository = repository
    }

    func execute(capriceID: String) throws -> AsyncThrowingStream<[Vote], Error> {
        guard !capriceID.isEmpty else { throw CastVoteError.invalidCaprice }
        return repository.observeVotes(capriceID: capriceID)
    }
}
