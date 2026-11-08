//
//  CapriceRepository.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

@MainActor
protocol CapriceRepository: AnyObject {
    func save(_ caprice: Caprice) async throws -> String
    func deleteCaprices(for userID: String) async throws

    func getCaprices(
        userID: String,
        limit: Int
    ) async throws -> [Caprice]
}
