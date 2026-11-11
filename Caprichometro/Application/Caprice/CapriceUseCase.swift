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
        imageURL: String = ""
    ) async throws -> Caprice {
        let builder = Caprice.Builder()
            .setUserID(userID)
            .setType(type)
            .setQuestion(question)
            .setOptions(answer1, answer2)
            .setImageURL(imageURL)
        let caprice = try builder.build()
        let documentID = try await repository.save(caprice)
        return try builder.setID(documentID).build()
    }
}
