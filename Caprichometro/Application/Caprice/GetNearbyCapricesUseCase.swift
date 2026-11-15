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

    init(
        capriceRepository: any NearbyCapriceRepository,
        userProfileRepository: any UserProfileRepository,
        locationRepository: any DeviceLocationRepository
    ) {
        self.capriceRepository = capriceRepository
        self.userProfileRepository = userProfileRepository
        self.locationRepository = locationRepository
    }

    func execute(userID: String) async throws -> [CapriceFeedItem] {
        guard !userID.isEmpty else { return [] }

        let location = try await locationRepository.currentApproximateLocation()
        var candidates: [Candidate] = []
        let caprices = try await capriceRepository.getDiscoverableCaprices()
        try Task.checkCancellation()

        for caprice in caprices {
            guard caprice.userID != userID,
                  let nearbyCell = caprice.nearbyCell, !nearbyCell.isEmpty,
                  let distance = NearbyCellGrid.distanceInMeters(from: location, toCellID: nearbyCell) else {
                continue
            }
            candidates.append(Candidate(caprice: caprice, distanceMeters: distance))
        }

        let selectedCandidates = candidates.sorted { left, right in
            if left.distanceMeters != right.distanceMeters {
                return left.distanceMeters < right.distanceMeters
            }
            if left.caprice.timestamp != right.caprice.timestamp {
                return left.caprice.timestamp > right.caprice.timestamp
            }
            return left.caprice.id < right.caprice.id
        }

        var authorsByID: [String: UserProfile] = [:]
        for authorID in Set(selectedCandidates.map(\.caprice.userID)) {
            try Task.checkCancellation()
            if let profile = try? await userProfileRepository.findByID(authorID) {
                authorsByID[authorID] = profile
            }
        }

        try Task.checkCancellation()
        return selectedCandidates.compactMap { candidate in
            let caprice = candidate.caprice
            guard let author = authorsByID[caprice.userID] else { return nil }
            return CapriceFeedItem(
                caprice: caprice,
                author: author,
                canOpenAuthorProfile: false,
                approximateDistanceMeters: candidate.distanceMeters
            )
        }
    }
}
