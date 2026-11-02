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

    func execute(
        userID: String,
        limit: Int
    ) async throws -> [Caprice] {
        return try await repository.getCaprices(
            userID: userID,
            limit: limit
        )
    }
}