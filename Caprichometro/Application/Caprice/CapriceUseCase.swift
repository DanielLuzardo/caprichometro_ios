//
//  CapriceUseCase.swift
//  Caprichometro
//
//  Created by Danii on 24/10/2026.
//

import Foundation

@MainActor
struct SaveCapriceUseCase {
    private let repository: any CapriceRepository

    init(repository: any CapriceRepository) {
        self.repository = repository
    }

    func execute(
        type: String,
        question: String,
        answer1: String,
        answer2: String,
        userID: String,
        imageURL: String = "",
        price: Double? = nil,
        visibleToUserIDs selectedUserIDs: [String]? = nil,
        nearbyCell: String? = nil,
        locationCell: String? = nil
    ) async throws -> Caprice {
        let visibilityList: [String]
        if let selectedUserIDs {
            visibilityList = Array(Set([userID] + selectedUserIDs.filter { !$0.isEmpty })).sorted()
        } else {
            // Nil preserves the old behavior for existing callers and legacy data.
            visibilityList = []
        }
        let builder = Caprice.Builder()
            .setUserID(userID)
            .setType(type)
            .setQuestion(question)
            .setOptions(answer1, answer2)
            .setImageURL(imageURL)
            .setPrice(price)
            .setVisibleToUserIDs(visibilityList)
            .setNearbyCell(nearbyCell)
            .setLocationCell(locationCell)
        let caprice = try builder.build()
        let documentID = try await repository.save(caprice)
        return try builder.setID(documentID).build()
    }
}
