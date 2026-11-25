import Foundation

@MainActor
struct GetFeedPollResultUseCase {
    private let voteRepository: any VoteRepository
    private let userProfileRepository: any UserProfileRepository

    init(
        voteRepository: any VoteRepository,
        userProfileRepository: any UserProfileRepository
    ) {
        self.voteRepository = voteRepository
        self.userProfileRepository = userProfileRepository
    }

    func execute(for caprice: Caprice) async throws -> FeedPollResult {
        let loadedVotes = try await voteRepository.getVotes(capriceID: caprice.id)
        try Task.checkCancellation()

        let votes = loadedVotes.filter {
            $0.capriceID == caprice.id && ($0.option == 1 || $0.option == 2)
        }
        let summary = VoteSummary(votes: votes)
        let outcome = StandardVerdictStrategy().calculate(summary: summary)
        let verdict = VerdictResult(outcome: outcome, summary: summary)

        let option1Voters = try await voterProfiles(for: 1, in: votes)
        let option2Voters = try await voterProfiles(for: 2, in: votes)

        return FeedPollResult(
            verdict: verdict,
            option1Voters: option1Voters,
            option2Voters: option2Voters
        )
    }

    private func voterProfiles(for option: Int, in votes: [Vote]) async throws -> [UserProfile] {
        let voterIDs = votes
            .filter { $0.option == option }
            .sorted { $0.timestamp < $1.timestamp }
            .map(\.voterID)
        var seenVoterIDs = Set<String>()
        let firstVoterIDs = voterIDs
            .filter { seenVoterIDs.insert($0).inserted }
            .prefix(3)

        var profiles: [UserProfile] = []
        for voterID in firstVoterIDs {
            try Task.checkCancellation()
            do {
                if let profile = try await userProfileRepository.findByID(voterID) {
                    profiles.append(profile)
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // A missing voter profile must not hide the poll result.
            }
        }

        return profiles
    }
}
