import Foundation

@MainActor
struct GetNearbyCapricesUseCase {
    private struct Candidate {
        let caprice: Caprice
        let distanceMeters: Double
    }

    private let capriceRepository: any NearbyCapriceRepository
    private let userProfileRepository: any UserProfileRepository
    private let locationRepository: any DeviceLocationRepository
    private let friendshipRepository: (any FriendshipRepository)?

    init(
        capriceRepository: any NearbyCapriceRepository,
        userProfileRepository: any UserProfileRepository,
        locationRepository: any DeviceLocationRepository,
        friendshipRepository: (any FriendshipRepository)? = nil
    ) {
        self.capriceRepository = capriceRepository
        self.userProfileRepository = userProfileRepository
        self.locationRepository = locationRepository
        self.friendshipRepository = friendshipRepository
    }

    func execute(userID: String) async throws -> [CapriceFeedItem] {
        var latestItems: [CapriceFeedItem] = []
        try await observeProgressiveFeed(userID: userID) { items, _ in
            latestItems = items
        }
        return latestItems
    }

    func observeCandidates(
        userID: String,
        onUpdate: @escaping @MainActor (
            [NearbyCapriceCandidate],
            Bool,
            Bool,
            NearbyCapricePageRequest?
        ) async -> Void
    ) async throws {
        guard !userID.isEmpty else {
            await onUpdate([], false, true, nil)
            return
        }

        // Arrancan en paralelo para que la consulta de caché de Firestore avance
        // mientras Core Location obtiene una ubicación reciente si hace falta.
        let locationTask = Task {
            try await locationRepository.currentApproximateLocation()
        }
        let blockedIDsTask = Task { () -> Set<String> in
            guard let friendshipRepository else { return [] }
            return Set(try await friendshipRepository.blockedUserIDs(for: userID))
        }
        defer {
            locationTask.cancel()
            blockedIDsTask.cancel()
        }

        try Task.checkCancellation()
        let location = try await locationTask.value
        try Task.checkCancellation()
        try await capriceRepository.streamFirstDiscoverableCapricePage(
            around: location,
            initialBatchSize: 5,
            pageSize: 20,
            includeCache: true
        ) { batch in
            try Task.checkCancellation()
            let blockedIDs = try await blockedIDsTask.value
            var latestBatch = batch
            var candidates = Self.makeNearbyCandidates(
                caprices: latestBatch.caprices,
                userID: userID,
                blockedIDs: blockedIDs,
                location: location
            )

            while candidates.isEmpty,
                  !latestBatch.isFromCache,
                  let repositoryToken = latestBatch.nextPageToken {
                try Task.checkCancellation()
                latestBatch = try await capriceRepository.loadNextDiscoverableCapricePage(
                    after: repositoryToken,
                    pageSize: 20
                )
                candidates = Self.makeNearbyCandidates(
                    caprices: latestBatch.caprices,
                    userID: userID,
                    blockedIDs: blockedIDs,
                    location: location
                )
            }

            let pageRequest = latestBatch.nextPageToken.map {
                NearbyCapricePageRequest(
                    viewerUserID: userID,
                    location: location,
                    blockedUserIDs: blockedIDs,
                    repositoryToken: $0
                )
            }
            await onUpdate(
                candidates,
                latestBatch.isFromCache,
                latestBatch.isComplete,
                pageRequest
            )
        }
    }

    func loadNextCandidates(
        userID: String,
        pageRequest: NearbyCapricePageRequest
    ) async throws -> NearbyCapriceCandidatePage {
        guard !userID.isEmpty, userID == pageRequest.viewerUserID else {
            return NearbyCapriceCandidatePage(candidates: [], nextPageRequest: nil)
        }

        var batch = try await capriceRepository.loadNextDiscoverableCapricePage(
            after: pageRequest.repositoryToken,
            pageSize: 20
        )
        var candidates = Self.makeNearbyCandidates(
            caprices: batch.caprices,
            userID: userID,
            blockedIDs: pageRequest.blockedUserIDs,
            location: pageRequest.location
        )

        // Skip pages containing only the viewer's posts, blocked authors or malformed records.
        while candidates.isEmpty, let repositoryToken = batch.nextPageToken {
            try Task.checkCancellation()
            batch = try await capriceRepository.loadNextDiscoverableCapricePage(
                after: repositoryToken,
                pageSize: 20
            )
            candidates = Self.makeNearbyCandidates(
                caprices: batch.caprices,
                userID: userID,
                blockedIDs: pageRequest.blockedUserIDs,
                location: pageRequest.location
            )
        }

        let nextPageRequest = batch.nextPageToken.map {
            NearbyCapricePageRequest(
                viewerUserID: userID,
                location: pageRequest.location,
                blockedUserIDs: pageRequest.blockedUserIDs,
                repositoryToken: $0
            )
        }
        return NearbyCapriceCandidatePage(
            candidates: candidates,
            nextPageRequest: nextPageRequest
        )
    }

    func hydrateCandidates(
        _ candidates: [NearbyCapriceCandidate],
        for viewerUserID: String? = nil
    ) async throws -> [CapriceFeedItem] {
        var authorsByID: [String: UserProfile] = [:]
        let authorIDs = Array(Set(candidates.map { $0.caprice.userID })).sorted()
        let maxConcurrentProfileQueries = 8

        for lowerBound in stride(from: 0, to: authorIDs.count, by: maxConcurrentProfileQueries) {
            try Task.checkCancellation()
            let upperBound = min(lowerBound + maxConcurrentProfileQueries, authorIDs.count)
            let profileBatch = try await withThrowingTaskGroup(
                of: (String, UserProfile?).self
            ) { group in
                for authorID in authorIDs[lowerBound..<upperBound] {
                    group.addTask { @MainActor in
                        try Task.checkCancellation()
                        do {
                            if let friendshipRepository,
                               let viewerUserID,
                               !viewerUserID.isEmpty,
                               try await friendshipRepository.isBlocked(between: viewerUserID, and: authorID) {
                                return (authorID, nil)
                            }
                            try Task.checkCancellation()
                            return (authorID, try await userProfileRepository.findByID(authorID))
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            return (authorID, nil)
                        }
                    }
                }

                var profiles: [String: UserProfile] = [:]
                for try await (authorID, profile) in group {
                    if let profile {
                        profiles[authorID] = profile
                    }
                }
                return profiles
            }
            authorsByID.merge(profileBatch) { _, new in new }
        }

        try Task.checkCancellation()
        return candidates.compactMap { candidate in
            guard let author = authorsByID[candidate.caprice.userID] else { return nil }
            return CapriceFeedItem(
                caprice: candidate.caprice,
                author: author,
                canOpenAuthorProfile: true,
                approximateDistanceMeters: candidate.distanceMeters
            )
        }
    }

    func observeProgressiveFeed(
        userID: String,
        onUpdate: @escaping @MainActor ([CapriceFeedItem], Bool) async -> Void
    ) async throws {
        guard !userID.isEmpty else {
            await onUpdate([], true)
            return
        }

        let location = try await locationRepository.currentApproximateLocation()
        let blockedIDs: Set<String>
        if let friendshipRepository {
            blockedIDs = Set(try await friendshipRepository.blockedUserIDs(for: userID))
        } else {
            blockedIDs = []
        }
        var authorsByID: [String: UserProfile] = [:]
        var attemptedAuthorIDs = Set<String>()

        try Task.checkCancellation()
        try await capriceRepository.streamDiscoverableCaprices(
            around: location,
            initialBatchSize: 5,
            pageSize: 20,
            includeCache: true
        ) { batch in
            try Task.checkCancellation()
            let candidates = Self.sortedCandidates(
                caprices: batch.caprices,
                currentUserID: userID,
                blockedIDs: blockedIDs,
                location: location
            )

            var seenAuthorIDs = Set<String>()
            let missingAuthorIDs = candidates.compactMap { candidate -> String? in
                let authorID = candidate.caprice.userID
                guard seenAuthorIDs.insert(authorID).inserted,
                      !attemptedAuthorIDs.contains(authorID) else {
                    return nil
                }
                return authorID
            }

            guard !missingAuthorIDs.isEmpty else {
                await onUpdate(Self.makeFeedItems(candidates, authorsByID: authorsByID), batch.isComplete)
                return
            }

            let chunkSize = 5
            for lowerBound in stride(from: 0, to: missingAuthorIDs.count, by: chunkSize) {
                try Task.checkCancellation()
                let upperBound = min(lowerBound + chunkSize, missingAuthorIDs.count)
                for authorID in missingAuthorIDs[lowerBound..<upperBound] {
                    attemptedAuthorIDs.insert(authorID)
                    do {
                        if let friendshipRepository,
                           try await friendshipRepository.isBlocked(between: userID, and: authorID) {
                            continue
                        }
                        if let profile = try await userProfileRepository.findByID(authorID) {
                            authorsByID[authorID] = profile
                        }
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        // Fail closed on block/profile read errors for an individual author.
                    }
                }

                let isLastChunk = upperBound == missingAuthorIDs.count
                await onUpdate(
                    Self.makeFeedItems(candidates, authorsByID: authorsByID),
                    batch.isComplete && isLastChunk
                )
            }
        }
    }

    private static func sortedCandidates(
        caprices: [Caprice],
        currentUserID: String,
        blockedIDs: Set<String>,
        location: ApproximateLocation
    ) -> [Candidate] {
        caprices.compactMap { caprice in
            guard caprice.userID != currentUserID,
                  !blockedIDs.contains(caprice.userID),
                  let nearbyCell = caprice.nearbyCell,
                  !nearbyCell.isEmpty,
                  let distance = NearbyCellGrid.distanceInMeters(from: location, toCellID: nearbyCell) else {
                return nil
            }
            return Candidate(caprice: caprice, distanceMeters: distance)
        }
        .sorted { left, right in
            if left.distanceMeters != right.distanceMeters {
                return left.distanceMeters < right.distanceMeters
            }
            if left.caprice.timestamp != right.caprice.timestamp {
                return left.caprice.timestamp > right.caprice.timestamp
            }
            return left.caprice.id < right.caprice.id
        }
    }

    private static func makeNearbyCandidates(
        caprices: [Caprice],
        userID: String,
        blockedIDs: Set<String>,
        location: ApproximateLocation
    ) -> [NearbyCapriceCandidate] {
        sortedCandidates(
            caprices: caprices,
            currentUserID: userID,
            blockedIDs: blockedIDs,
            location: location
        ).map {
            NearbyCapriceCandidate(
                caprice: $0.caprice,
                distanceMeters: $0.distanceMeters
            )
        }
    }

    private static func makeFeedItems(
        _ candidates: [Candidate],
        authorsByID: [String: UserProfile]
    ) -> [CapriceFeedItem] {
        candidates.compactMap { candidate in
            guard let author = authorsByID[candidate.caprice.userID] else { return nil }
            return CapriceFeedItem(
                caprice: candidate.caprice,
                author: author,
                canOpenAuthorProfile: true,
                approximateDistanceMeters: candidate.distanceMeters
            )
        }
    }

}
