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
        let caprice = Caprice(
            id: "",
            userID: userID,
            type: type,
            question: question,
            answer1: answer1,
            answer2: answer2,
            timestamp: Int64(Date().timeIntervalSince1970 * 1_000),
            imageURL: imageURL
        )

        let documentID = try await repository.save(caprice)

        return Caprice(
            id: documentID,
            userID: caprice.userID,
            type: caprice.type,
            question: caprice.question,
            answer1: caprice.answer1,
            answer2: caprice.answer2,
            timestamp: caprice.timestamp,
            imageURL: caprice.imageURL
        )
    }
}
