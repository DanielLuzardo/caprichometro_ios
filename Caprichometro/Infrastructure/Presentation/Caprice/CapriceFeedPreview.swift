#if DEBUG
import Foundation
import SwiftUI

@MainActor
struct CapriceFeedPreviewHost: View {
    private let graph = CapriceFeedPreviewGraph()

    var body: some View {
        NavigationStack {
            CapriceFeedView(
                viewModel: graph.feedViewModel,
                nearbyViewModel: graph.nearbyViewModel,
                onSearchFriends: {},
                ownCapriceViewModel: graph.ownCapriceViewModel,
                onOpenProfile: {},
                onRetryOwnCaprice: {},
                feedPollResultViewModel: graph.pollResultViewModel
            )
        }
        .environment(graph.friendRequestsViewModel)
        .environment(UserAvatarStore(isEnabled: false))
        .preferredColorScheme(.dark)
        .task {
            await graph.friendRequestsViewModel.load()
            await graph.feedViewModel.loadIfNeeded(friends: graph.friendRequestsViewModel.friends)
            await graph.ownCapriceViewModel.observe()
        }
    }
}

@MainActor
private final class CapriceFeedPreviewGraph {
    private let repository: CapriceFeedPreviewRepository

    let feedViewModel: CapriceFeedViewModel
    let nearbyViewModel: NearbyCapriceFeedViewModel
    let ownCapriceViewModel: OwnActiveCapriceViewModel
    let friendRequestsViewModel: FriendRequestsViewModel
    let pollResultViewModel: FeedPollResultViewModel

    init() {
        let viewerID = "preview_viewer"
        let now = Int64(Date().timeIntervalSince1970 * 1_000)
        let viewer = UserProfile(
            id: viewerID,
            username: "dani",
            createdAt: Date()
        )
        let friends = [
            UserProfile(id: "preview_friend_1", username: "lucia", createdAt: Date()),
            UserProfile(id: "preview_friend_2", username: "marcos", createdAt: Date()),
            UserProfile(id: "preview_friend_3", username: "ines", createdAt: Date())
        ]

        let caprices = [
            Caprice(
                id: "preview_caprice_1",
                userID: friends[0].id,
                type: "Compra",
                question: "¿Me compro 200 estas zapatillas?",
                answer1: "Sí, cómprateeeelas",
                answer2: "No, ahorra",
                price: 84.90,
                timestamp: now - 60_000,
                visibleToUserIDs: [viewerID, friends[0].id]
            ),
            Caprice(
                id: "preview_caprice_2",
                userID: friends[1].id,
                type: "Plan",
                question: "¿Me apunto a la escapada este finde?",
                answer1: "Sí, hazlo",
                answer2: "No, esta vez no",
                timestamp: now - 12 * 60_000,
                visibleToUserIDs: [viewerID, friends[1].id]
            ),
            Caprice(
                id: "preview_caprice_3",
                userID: friends[2].id,
                type: "Compra",
                question: "¿Cambio ya de móvil?",
                answer1: "Sí, toca renovarlo",
                answer2: "No, aguannnta un pocooo",
                price: 699,
                timestamp: now - 28 * 60_000,
                visibleToUserIDs: [viewerID, friends[2].id]
            ),
            Caprice(
                id: "preview_caprice_4",
                userID: friends[0].id,
                type: "Plan",
                question: "¿Voy a correr antes de cenar?",
                answer1: "Sí, sal a correr",
                answer2: "No, descansa hoy",
                timestamp: now - 48 * 60_000,
                visibleToUserIDs: [viewerID, friends[0].id]
            )
        ]

        let friendships = friends.map { friend in
            Friendship(
                id: [viewerID, friend.id].sorted().joined(separator: "_"),
                memberIDs: [viewerID, friend.id].sorted(),
                requestedBy: viewerID,
                status: .accepted,
                createdAt: Date(),
                updatedAt: Date()
            )
        }

        let votes = [
            "preview_caprice_2": [
                Vote(capriceID: "preview_caprice_2", voterID: viewerID, option: 1, timestamp: now - 600_000),
                Vote(capriceID: "preview_caprice_2", voterID: friends[0].id, option: 1, timestamp: now - 590_000),
                Vote(capriceID: "preview_caprice_2", voterID: friends[2].id, option: 2, timestamp: now - 580_000)
            ],
            "preview_caprice_3": [
                Vote(capriceID: "preview_caprice_3", voterID: friends[0].id, option: 1, timestamp: now - 1_600_000),
                Vote(capriceID: "preview_caprice_3", voterID: friends[1].id, option: 2, timestamp: now - 1_590_000)
            ]
        ]

        repository = CapriceFeedPreviewRepository(
            profiles: [viewer] + friends,
            friendships: friendships,
            caprices: caprices + [
                Caprice(
                    id: "preview_own_active",
                    userID: viewerID,
                    type: "Compra",
                    question: "¿Me compro un café?",
                    answer1: "Sí, date el capricho",
                    answer2: "No, mejor en casa",
                    timestamp: now - 90_000,
                    visibleToUserIDs: [viewerID]
                )
            ],
            votes: votes
        )

        let friendshipLoadUseCase = LoadIncomingFriendRequestsUseCase(
            friendshipReadRepository: repository,
            userBlockRepository: repository,
            userProfileRepository: repository
        )
        let capriceLoadUseCase = GetCapricesUseCase(repository: repository)
        let getFriendsCapricesUseCase = GetFriendsCapricesUseCase(
            loadFriendsUseCase: friendshipLoadUseCase,
            getCapricesUseCase: capriceLoadUseCase
        )
        let locationRepository = CapriceFeedPreviewRepository.locationRepository

        feedViewModel = CapriceFeedViewModel(
            getFriendsCapricesUseCase: getFriendsCapricesUseCase,
            locationRepository: locationRepository,
            userProfileRepository: repository,
            currentUserIDProvider: { viewerID }
        )

        let nearbyUseCase = GetNearbyCapricesUseCase(
            capriceRepository: repository,
            userProfileRepository: repository,
            locationRepository: locationRepository,
            userBlockRepository: repository
        )
        nearbyViewModel = NearbyCapriceFeedViewModel(getNearbyCapricesUseCase: nearbyUseCase)

        ownCapriceViewModel = OwnActiveCapriceViewModel(
            observeUseCase: ObserveOwnActiveCapriceUseCase(repository: repository),
            getProfileUseCase: GetUserProfileUseCase(repository: repository),
            currentUserIDProvider: { viewerID }
        )

        let respondUseCase = RespondToFriendRequestUseCase(friendshipMutationRepository: repository)
        friendRequestsViewModel = FriendRequestsViewModel(
            loadUseCase: friendshipLoadUseCase,
            observeUseCase: ObserveFriendshipsUseCase(friendshipReadRepository: repository),
            respondUseCase: respondUseCase,
            removeFriendUseCase: RemoveFriendUseCase(friendshipMutationRepository: repository),
            blockUserUseCase: BlockUserUseCase(userBlockRepository: repository),
            currentUserIDProvider: { viewerID }
        )

        pollResultViewModel = FeedPollResultViewModel(
            getFeedPollResultUseCase: GetFeedPollResultUseCase(
                voteRepository: repository,
                userProfileRepository: repository
            )
        )
    }
}

@MainActor
private final class CapriceFeedPreviewRepository: CapriceRepository,
    NearbyCapriceRepository,
    OwnCapriceObservationRepository,
    UserProfileRepository,
    FriendshipRepository,
    VoteRepository,
    DeviceLocationRepository {

    static let locationRepository = CapriceFeedPreviewRepository()

    private var profiles: [String: UserProfile]
    private var friendships: [Friendship]
    private var caprices: [Caprice]
    private var votes: [String: [Vote]]

    init(
        profiles: [UserProfile] = [],
        friendships: [Friendship] = [],
        caprices: [Caprice] = [],
        votes: [String: [Vote]] = [:]
    ) {
        self.profiles = Dictionary(uniqueKeysWithValues: profiles.map { ($0.id, $0) })
        self.friendships = friendships
        self.caprices = caprices
        self.votes = votes
    }

    var authorizationStatus: DeviceLocationAuthorizationStatus { .authorized }

    func currentApproximateLocation() async throws -> ApproximateLocation {
        try ApproximateLocation(latitude: 28.12, longitude: -15.43)
    }

    func save(_ caprice: Caprice) async throws -> String { caprice.id }
    func deleteCaprices(for userID: String) async throws {}

    func getCaprices(userID: String, limit: Int) async throws -> [Caprice] {
        Array(caprices.filter { $0.userID == userID }.sorted { $0.timestamp > $1.timestamp }.prefix(limit))
    }

    func getDiscoverableCaprices() async throws -> [Caprice] { [] }

    func streamDiscoverableCaprices(
        initialBatchSize: Int,
        pageSize: Int,
        includeCache: Bool,
        onBatch: @escaping NearbyCapriceBatchHandler
    ) async throws {
        try await onBatch(NearbyCapriceBatch(caprices: [], isFromCache: false, isComplete: true))
    }

    func observeCaprices(userID: String) -> AsyncThrowingStream<[Caprice], Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(caprices.filter { $0.userID == userID })
            continuation.finish()
        }
    }

    func isUsernameAvailable(_ username: String) async throws -> Bool { true }
    func findByUsername(_ username: String) async throws -> UserProfile? {
        profiles.values.first { $0.username == username }
    }
    func findUsernames(matchingPrefix prefix: String, limit: Int) async throws -> [String] {
        let usernames = profiles.values.map(\.username).filter { $0.hasPrefix(prefix) }
        return Array(usernames.sorted().prefix(max(0, limit)))
    }
    func save(_ profile: UserProfile) async throws { profiles[profile.id] = profile }
    func findByID(_ userID: String) async throws -> UserProfile? { profiles[userID] }
    func deleteProfile(for userID: String) async throws { profiles[userID] = nil }
    func updateBiography(_ biography: String, for userID: String) async throws {}
    func updatePhotoURL(_ photoURL: String, for userID: String) async throws {}
    func updateLocationCell(_ locationCell: String, for userID: String) async throws {}

    func sendRequest(from requesterID: String, to recipientID: String) async throws {}
    func incomingRequests(for userID: String) async throws -> [Friendship] {
        friendships.filter {
            $0.status == .pending && $0.memberIDs.contains(userID) && $0.requestedBy != userID
        }
    }
    func acceptedFriendships(for userID: String) async throws -> [Friendship] {
        friendships.filter { $0.status == .accepted && $0.memberIDs.contains(userID) }
    }
    func observeFriendships(for userID: String) -> AsyncThrowingStream<[Friendship], Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(friendships.filter { $0.memberIDs.contains(userID) })
            continuation.finish()
        }
    }
    func removeFriendship(between userID: String, and friendID: String) async throws {}
    func deleteFriendships(for userID: String) async throws {}
    func deleteBlocks(for userID: String) async throws {}
    func blockUser(_ blockedUserID: String, by blockerID: String) async throws {}
    func blockedUserIDs(for userID: String) async throws -> [String] { [] }
    func unblockUser(_ blockedUserID: String, by blockerID: String) async throws {}
    func isBlocked(between userID: String, and otherUserID: String) async throws -> Bool { false }
    func respond(to friendshipID: String, by userID: String, with decision: FriendRequestDecision) async throws {}

    func castVote(_ vote: Vote) async throws -> Vote {
        votes[vote.capriceID, default: []].append(vote)
        return vote
    }
    func updateVote(_ vote: Vote) async throws -> Vote {
        guard let index = votes[vote.capriceID]?.firstIndex(where: { $0.voterID == vote.voterID }) else {
            throw CastVoteError.voteNotFound
        }
        votes[vote.capriceID]?[index] = vote
        return vote
    }
    func getUserVote(capriceID: String, voterID: String) async throws -> Vote? {
        votes[capriceID]?.first { $0.voterID == voterID }
    }
    func getVotes(capriceID: String) async throws -> [Vote] { votes[capriceID] ?? [] }
    func observeVotes(capriceID: String) -> AsyncThrowingStream<[Vote], Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(votes[capriceID] ?? [])
            continuation.finish()
        }
    }
}

#Preview("Feed con 4 caprichos") {
    CapriceFeedPreviewHost()
}
#endif
