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

    func getCaprices(
        userIDs: [String],
        limitPerUser: Int
    ) async throws -> [Caprice]
}

extension CapriceRepository {
    func getCaprices(
        userIDs: [String],
        limitPerUser: Int
    ) async throws -> [Caprice] {
        guard limitPerUser > 0 else { return [] }
        var caprices: [Caprice] = []
        for userID in Set(userIDs).sorted() {
            try Task.checkCancellation()
            caprices.append(contentsOf: try await getCaprices(
                userID: userID,
                limit: limitPerUser
            ))
        }
        return caprices
    }
}
