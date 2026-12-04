//
//  GetCapricesUseCase.swift
//  Caprichometro
//
//  Created by Danii on 02/11/2026.
//


@MainActor
struct GetCapricesUseCase {
    private let repository: any CapriceRepository

    init(repository: any CapriceRepository) {
        self.repository = repository
    }

    func count(for userID: String) async throws -> Int {
        try await repository.countCaprices(for: userID)
    }

    func execute(
        userID: String,
        limit: Int
    ) async throws -> [Caprice] {
        return try await repository.getCaprices(
            userID: userID,
            limit: limit
        )
    }

    func execute(
        userIDs: [String],
        limitPerUser: Int
    ) async throws -> [Caprice] {
        guard limitPerUser > 0 else { return [] }
        return try await repository.getCaprices(
            userIDs: userIDs,
            limitPerUser: limitPerUser
        )
    }
}
